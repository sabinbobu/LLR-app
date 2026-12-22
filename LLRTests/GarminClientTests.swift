import XCTest
@testable import LLR

final class GarminClientTests: XCTestCase {
    func testTokenIsReusedAndSurvivesANewClient() async throws {
        let rig = Rig([.init(200), .init(200), .init(200)])
        _ = try await rig.client.json(rig.endpoint)
        _ = try await rig.client.json(rig.endpoint)
        _ = try await rig.makeClient().json(rig.endpoint)
        XCTAssertEqual(rig.server.tokenCalls, 1)
    }

    func testAStoredTokenIsNotUsedWithAnotherKey() async throws {
        let rig = Rig([.init(200), .init(200)])
        _ = try await rig.client.json(rig.endpoint)
        // What a key change in the instant before the old key's token is saved leaves behind.
        rig.credentials.set("other-key", for: GarminKeychain.keyAccount)
        _ = try await rig.makeClient().json(rig.endpoint)
        XCTAssertEqual(rig.server.tokenCalls, 2)
    }

    func testATokenStoredWithoutItsKeyIsRenewed() async throws {
        let rig = Rig([.init(200)])
        rig.credentials.set(#"{"jwt":"h.e30.s","expiresAt":2000000000}"#, for: GarminKeychain.tokenAccount)
        _ = try await rig.client.json(rig.endpoint)
        XCTAssertEqual(rig.server.tokenCalls, 1)
    }

    func testTokenRenewsInsideItsLastHour() async throws {
        let rig = Rig([.init(200), .init(200)])
        _ = try await rig.client.json(rig.endpoint)
        rig.clock.advance(86_400 - 3_500)
        _ = try await rig.client.json(rig.endpoint)
        XCTAssertEqual(rig.server.tokenCalls, 2)
    }

    func testA401RenewsOnceThenRetries() async throws {
        let rig = Rig([.init(401), .init(200, "{\"a\":1}")])
        let body = try await rig.client.json(rig.endpoint)
        XCTAssertEqual(body, Data("{\"a\":1}".utf8))
        XCTAssertEqual(rig.server.tokenCalls, 2)
    }

    func testASecond401MeansTheKeyIsBad() async {
        let rig = Rig([.init(401), .init(401)])
        await assertThrows(.badKey) { try await rig.client.json(rig.endpoint) }
    }

    func testARejectedKeySaysSo() async {
        let rig = Rig([], tokenStatus: 403)
        await assertThrows(.badKey) { try await rig.client.json(rig.endpoint) }
    }

    func testARefusedRenewalIsNotTakenForAMissingBlock() async {
        for (status, expected) in [(400, GarminError.badKey), (404, .badKey), (408, .server(408)), (425, .server(425)),
                                   (429, .rateLimited), (500, .server(500))] {
            let rig = Rig([], tokenStatus: status)
            await assertThrows(expected) { try await rig.client.json(rig.endpoint) }
        }
    }

    func testNoKeyNeverReachesTheNetwork() async {
        let rig = Rig([.init(200)], key: nil)
        await assertThrows(.missingKey) { try await rig.client.json(rig.endpoint) }
        XCTAssertTrue(rig.server.requests.isEmpty)
    }

    func testRetryAfterIsHonouredAndCapped() async throws {
        let rig = Rig([.init(429, retryAfter: "7"), .init(503, retryAfter: "9000"), .init(200)])
        _ = try await rig.client.json(rig.endpoint)
        XCTAssertTrue(rig.clock.sleeps.contains(7))
        XCTAssertTrue(rig.clock.sleeps.contains(60))
    }

    func testGivesUpAfterFourAttempts() async {
        let rig = Rig(Array(repeating: .init(500), count: 6))
        await assertThrows(.server(500)) { try await rig.client.json(rig.endpoint) }
        XCTAssertEqual(rig.server.requests.count, 4)
    }

    func testANotFoundIsNotRetried() async {
        let rig = Rig([.init(404), .init(200)])
        await assertThrows(.server(404)) { try await rig.client.json(rig.endpoint) }
        XCTAssertEqual(rig.server.requests.count, 1)
    }

    func testBudgetStopsTheRun() async throws {
        let rig = Rig([.init(200), .init(200), .init(200)], budget: 2)
        _ = try await rig.client.json(rig.endpoint)
        _ = try await rig.client.json(rig.endpoint)
        await assertThrows(.budgetSpent) { try await rig.client.json(rig.endpoint) }
    }

    func testRequestsStartAtLeastASecondApart() async throws {
        let rig = Rig([.init(200), .init(200), .init(200)])
        for _ in 0..<3 { _ = try await rig.client.json(rig.endpoint) }
        let starts = rig.server.startTimes
        XCTAssertEqual(starts.count, 4) // the token exchange counts too
        for (a, b) in zip(starts, starts.dropFirst()) { XCTAssertGreaterThanOrEqual(b.timeIntervalSince(a), 1) }
    }

    func testBlankBodyMeansNoData() async throws {
        let rig = Rig([.init(200, " \n")])
        let body = try await rig.client.json(rig.endpoint)
        XCTAssertNil(body)
    }

    func testAnUnreadableAnswerIsNotTakenForNoData() async throws {
        for body in ["<html>Down for maintenance</html>", "[{\"calendarDate\":\"2026-12"] {
            let rig = Rig([.init(200, body)])
            await assertThrows(.unreadable) { try await rig.client.json(rig.endpoint) }
        }
        let rig = Rig([.init(200, "null")])
        let null = try await rig.client.json(rig.endpoint)
        XCTAssertEqual(null, Data("null".utf8), "null is valid JSON")
    }

    func testEndpointURLs() {
        let base = "https://personal.connectapi.garmin.com"
        let (start, end) = ("2026-12-01", "2026-12-02")
        XCTAssertEqual([GarminEndpoint.sleepSummaries(start, end), .hrvSummaries(start, end), .vo2max(start, end), .heartRate(end),
                        .activities(start, end, offset: 100, limit: 50)].map(\.url.absoluteString), [
            base + "/sleep-service/sleep/dailySleepSummariesByDate?startDate=2026-12-01&endDate=2026-12-02",
            base + "/hrv-service/hrv/daily/2026-12-01/2026-12-02",
            base + "/metrics-service/metrics/maxmet/daily/2026-12-01/2026-12-02",
            base + "/wellness-service/wellness/dailyHeartRate?date=2026-12-02",
            base + "/activitylist-service/activities/search/activities?start=100&limit=50&startDate=2026-12-01&endDate=2026-12-02",
        ])
    }

    func testOfflineIsNamed() async {
        let rig = Rig([.init(200)])
        rig.server.failure = URLError(.notConnectedToInternet)
        await assertThrows(.offline) { try await rig.client.json(rig.endpoint) }
    }

    func testTheKeyGoesOnlyToTheTokenExchange() async throws {
        let rig = Rig([.init(200)])
        _ = try await rig.client.json(rig.endpoint)
        let data = try XCTUnwrap(rig.server.requests.first)
        XCTAssertEqual(data.url?.absoluteString,
                       "https://personal.connectapi.garmin.com/usersummary-service/v2/dailysummaries?startDate=2026-12-01&endDate=2026-12-02")
        XCTAssertTrue(data.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
        XCTAssertFalse("\(data.allHTTPHeaderFields ?? [:])".contains("secret-key"))
    }

    func testATokenForAKeyChangedMeanwhileIsNotKept() async {
        for newKey in ["other-key", ""] {
            let clock = StubClock(), credentials = StubCredentials(key: "old-key")
            let server = StubGarmin(clock: clock, replies: [.init(200)], tokenStatus: 200)
            let client = GarminClient(credentials: credentials, transport: { request in
                credentials.set(newKey, for: GarminKeychain.keyAccount)
                return try server.respond(to: request)
            }, now: { clock.now }, sleep: { clock.sleep($0) })
            do {
                _ = try await client.json(.heartRate("2026-12-02"))
                XCTFail("expected a cancellation")
            } catch {
                XCTAssertTrue(error is CancellationError, "\(error)")
            }
            XCTAssertNil(credentials.value(GarminKeychain.tokenAccount))
            XCTAssertTrue(server.requests.isEmpty, "the old account must not be read")
        }
    }

    func testMalformedTokenIsRejected() {
        XCTAssertThrowsError(try GarminToken(jwt: "nope", key: "k"))
        XCTAssertThrowsError(try GarminToken(jwt: "a.b.c", key: "k"))
    }

    private func assertThrows(_ expected: GarminError, _ body: () async throws -> Data?, line: UInt = #line) async {
        do {
            _ = try await body()
            XCTFail("expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? GarminError, expected, line: line)
        }
    }
}

struct StubReply {
    let status: Int
    let body: String
    let retryAfter: String?
    init(_ status: Int, _ body: String = "{}", retryAfter: String? = nil) {
        (self.status, self.body, self.retryAfter) = (status, body, retryAfter)
    }
}

/// Sleeping advances the clock, so waits are instant and measurable.
final class StubClock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = Date(timeIntervalSince1970: 1_800_000_000)
    private var slept: [TimeInterval] = []
    var now: Date { lock.withLock { time } }
    var sleeps: [TimeInterval] { lock.withLock { slept } }
    func advance(_ seconds: TimeInterval) { lock.withLock { time += seconds } }
    func sleep(_ seconds: TimeInterval) { lock.withLock { time += seconds; slept.append(seconds) } }
}

final class StubCredentials: GarminCredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]
    init(key: String?) { values[GarminKeychain.keyAccount] = key }
    func value(_ account: String) -> String? { lock.withLock { values[account] } }
    func set(_ value: String, for account: String) { lock.withLock { values[account] = value } }
}

final class StubGarmin: @unchecked Sendable {
    private let lock = NSLock()
    private let clock: StubClock
    var tokenStatus: Int
    private var replies: [StubReply]
    private(set) var requests: [URLRequest] = []
    private(set) var startTimes: [Date] = []
    private(set) var tokenCalls = 0
    var failure: URLError?
    /// Answers by URL instead of in order, for runs too long to script.
    var route: (@Sendable (String) -> StubReply)?

    init(clock: StubClock, replies: [StubReply], tokenStatus: Int) {
        (self.clock, self.replies, self.tokenStatus) = (clock, replies, tokenStatus)
    }

    func respond(to request: URLRequest) throws -> (Data, HTTPURLResponse) {
        try lock.withLock {
            if let failure { throw failure }
            startTimes.append(clock.now)
            if request.url!.path().hasSuffix("personal-api-key/token") {
                tokenCalls += 1
                return (Data(Self.jwt(expiring: clock.now.addingTimeInterval(86_400)).utf8), reply(request, tokenStatus, nil))
            }
            requests.append(request)
            if let route {
                let next = route(request.url!.absoluteString)
                return (Data(next.body.utf8), reply(request, next.status, next.retryAfter))
            }
            guard !replies.isEmpty else { throw URLError(.badServerResponse) }
            let next = replies.removeFirst()
            return (Data(next.body.utf8), reply(request, next.status, next.retryAfter))
        }
    }

    private func reply(_ request: URLRequest, _ status: Int, _ retryAfter: String?) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                        headerFields: retryAfter.map { ["Retry-After": $0] })!
    }

    static func jwt(expiring date: Date) -> String {
        let payload = Data("{\"exp\":\(Int(date.timeIntervalSince1970))}".utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        return "h.\(payload).s"
    }
}

struct Rig {
    let clock = StubClock()
    let server: StubGarmin
    let client: GarminClient
    let credentials: StubCredentials
    private let budget: Int
    let endpoint = GarminEndpoint.dailySummaries("2026-12-01", "2026-12-02")

    init(_ replies: [StubReply], key: String? = "secret-key", tokenStatus: Int = 200, budget: Int = 150) {
        server = StubGarmin(clock: clock, replies: replies, tokenStatus: tokenStatus)
        credentials = StubCredentials(key: key)
        self.budget = budget
        client = Self.client(credentials, budget, server, clock)
    }

    func makeClient() -> GarminClient { Self.client(credentials, budget, server, clock) }

    private static func client(_ credentials: StubCredentials, _ budget: Int, _ server: StubGarmin, _ clock: StubClock) -> GarminClient {
        GarminClient(credentials: credentials, options: .init(budget: budget),
                     transport: { try server.respond(to: $0) }, now: { clock.now }, sleep: { clock.sleep($0) })
    }
}
