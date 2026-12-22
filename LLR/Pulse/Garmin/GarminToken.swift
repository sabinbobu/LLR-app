import Foundation

/// The short-lived session token Garmin trades for the personal API key.
struct GarminToken: Codable, Equatable {
    /// The key it was traded for: it opens that key's account, whichever key is the current one.
    let key: String
    let jwt: String
    let expiresAt: Date

    /// Renewed this early so a token can't lapse in the middle of a sync.
    static let renewalWindow: TimeInterval = 3600

    func needsRenewal(at now: Date) -> Bool { expiresAt.timeIntervalSince(now) < Self.renewalWindow }

    /// Reads `exp` without checking the signature: it only schedules the renewal.
    init(jwt: String, key: String) throws {
        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw GarminError.unreadable }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        // Foundation rejects base64 without padding, which JWTs always leave off.
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        struct Claims: Decodable { let exp: Double }
        guard let data = Data(base64Encoded: payload), let claims = try? JSONDecoder().decode(Claims.self, from: data) else {
            throw GarminError.unreadable
        }
        self.key = key
        self.jwt = jwt
        expiresAt = Date(timeIntervalSince1970: claims.exp)
    }
}

/// Where the key and token are kept; tests swap in memory.
protocol GarminCredentialStore: Sendable {
    func value(_ account: String) -> String?
    func set(_ value: String, for account: String)
}

extension GarminCredentialStore {
    /// The archive was fetched with another key, which may be another person's.
    var hasNewKey: Bool { value(GarminKeychain.archiveKeyAccount) != value(GarminKeychain.keyAccount) }
}

struct GarminKeychain: GarminCredentialStore {
    static let keyAccount = "garminApiKey"
    /// The key the archive was fetched with, which tells a new account's key from the same one.
    static let archiveKeyAccount = "garminArchiveKey"
    static let tokenAccount = "garminToken"

    func value(_ account: String) -> String? { KeychainStore.get(account) }
    func set(_ value: String, for account: String) { KeychainStore.set(value, for: account) }
}
