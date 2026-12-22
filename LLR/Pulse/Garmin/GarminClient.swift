import Foundation

/// Talks to Garmin with the user's own personal key. One instance per sync run: the budget is per instance.
actor GarminClient {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    struct Options {
        var budget = 150
        var minInterval: TimeInterval = 1
        var maxAttempts = 4
        var timeout: TimeInterval = 30
    }

    private let credentials: GarminCredentialStore
    private let transport: Transport
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let options: Options
    private var token: GarminToken?
    private var nextSlot = Date.distantPast
    private(set) var requestsUsed = 0

    init(credentials: GarminCredentialStore = GarminKeychain(),
         options: Options = Options(),
         transport: @escaping Transport = GarminClient.live,
         now: @escaping @Sendable () -> Date = { .now },
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.credentials = credentials
        self.options = options
        self.transport = transport
        self.now = now
        self.sleep = sleep
    }

    /// The raw body, or nil when it is empty, which is how Garmin says "no data".
    func json(_ endpoint: GarminEndpoint) async throws -> Data? {
        var attempt = 1
        var renewed = false
        while true {
            guard requestsUsed < options.budget else { throw GarminError.budgetSpent }
            requestsUsed += 1
            // Before the slot: a renewal is itself a request to Garmin.
            let jwt = try await currentToken().jwt
            var request = URLRequest(url: endpoint.url, timeoutInterval: options.timeout)
            request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await send(request)
            switch response.statusCode {
            case 200..<300:
                guard data.contains(where: { !Self.whitespace.contains($0) }) else { return nil }
                // An error page or a cut-off body would otherwise be filed as a finished stretch with no data.
                guard (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) != nil else { throw GarminError.unreadable }
                return data
            case 401:
                guard !renewed else { throw GarminError.badKey }
                renewed = true
                try await renew()
            case let status where status == 429 || status >= 500:
                guard attempt < options.maxAttempts else { throw status == 429 ? GarminError.rateLimited : .server(status) }
                try await sleep(backoff(attempt, retryAfter: response.value(forHTTPHeaderField: "Retry-After")))
                attempt += 1
            case let status:
                throw GarminError.server(status)
            }
        }
    }

    /// Trades the key for a token, which is all "Test connection" needs to prove the key works.
    func renew() async throws {
        guard let key = credentials.value(GarminKeychain.keyAccount), !key.isEmpty else { throw GarminError.missingKey }
        var request = URLRequest(url: GarminEndpoint.base.appending(path: GarminEndpoint.tokenPath), timeoutInterval: options.timeout)
        request.httpMethod = "POST"
        request.setValue("ApiKey \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        let (data, response) = try await send(request)
        // The key can be replaced or removed meanwhile; saving this token would keep reading the old account.
        guard credentials.value(GarminKeychain.keyAccount) == key else { throw CancellationError() }
        switch response.statusCode {
        case 200..<300: break
        case 429: throw GarminError.rateLimited
        // A sync takes a 4xx for "nothing in this block", which a refused key must not pass for.
        case 400..<500 where ![408, 425].contains(response.statusCode): throw GarminError.badKey
        default: throw GarminError.server(response.statusCode)
        }
        let fresh = try GarminToken(jwt: String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines), key: key)
        token = fresh
        if let stored = try? JSONEncoder().encode(fresh) {
            credentials.set(String(decoding: stored, as: UTF8.self), for: GarminKeychain.tokenAccount)
        }
    }

    private func currentToken() async throws -> GarminToken {
        // The key can change between `renew`'s check and its save, which leaves the old account's token stored.
        if token == nil, let stored = credentials.value(GarminKeychain.tokenAccount),
           let saved = try? JSONDecoder().decode(GarminToken.self, from: Data(stored.utf8)),
           saved.key == credentials.value(GarminKeychain.keyAccount) {
            token = saved
        }
        if token?.needsRenewal(at: now()) ?? true { try await renew() }
        guard let token else { throw GarminError.unreadable }
        return token
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        // Reserved before waiting, so two callers can't share a slot while one of them sleeps.
        let wait = nextSlot.timeIntervalSince(now())
        nextSlot = max(now(), nextSlot).addingTimeInterval(options.minInterval)
        if wait > 0 { try await sleep(wait) }
        do {
            return try await transport(request)
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .timedOut: throw GarminError.timedOut
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .cannotFindHost: throw GarminError.offline
            default: throw GarminError.server(error.errorCode)
            }
        }
    }

    private func backoff(_ attempt: Int, retryAfter: String?) -> TimeInterval {
        // Capped: a long Retry-After would otherwise hold the sync open for as long as the server likes.
        if let seconds = retryAfter.flatMap(TimeInterval.init), seconds >= 0 { return min(seconds, 60) }
        let base = pow(2, Double(attempt - 1))
        return base + .random(in: 0..<base)
    }

    private static let whitespace: Set<UInt8> = [0x20, 0x09, 0x0A, 0x0D]

    // Ephemeral: the shared session would leave health data in the on-disk URL cache.
    private static let session = URLSession(configuration: .ephemeral)

    static let live: Transport = { request in
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GarminError.unreadable }
        return (data, http)
    }
}
