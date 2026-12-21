import Foundation

/// The short-lived session token Garmin trades for the personal API key.
struct GarminToken: Codable, Equatable {
    let jwt: String
    let expiresAt: Date

    /// Renewed this early so a token can't lapse in the middle of a sync.
    static let renewalWindow: TimeInterval = 3600

    func needsRenewal(at now: Date) -> Bool { expiresAt.timeIntervalSince(now) < Self.renewalWindow }

    /// Reads `exp` without checking the signature: it only schedules the renewal.
    init(jwt: String) throws {
        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw GarminError.unreadable }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        // Foundation rejects base64 without padding, which JWTs always leave off.
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        struct Claims: Decodable { let exp: Double }
        guard let data = Data(base64Encoded: payload), let claims = try? JSONDecoder().decode(Claims.self, from: data) else {
            throw GarminError.unreadable
        }
        self.jwt = jwt
        expiresAt = Date(timeIntervalSince1970: claims.exp)
    }
}

/// Where the key and token are kept; tests swap in memory.
protocol GarminCredentialStore: Sendable {
    func value(_ account: String) -> String?
    func set(_ value: String, for account: String)
}

struct GarminKeychain: GarminCredentialStore {
    static let keyAccount = "garminApiKey"
    static let tokenAccount = "garminToken"

    func value(_ account: String) -> String? { KeychainStore.get(account) }
    func set(_ value: String, for account: String) { KeychainStore.set(value, for: account) }
}
