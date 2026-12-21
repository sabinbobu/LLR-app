import Foundation

enum GarminError: LocalizedError, Equatable {
    case missingKey, badKey, budgetSpent, rateLimited, server(Int), offline, timedOut, unreadable

    var errorDescription: String? {
        switch self {
        case .missingKey: "Add your Garmin key to connect."
        case .badKey: "Garmin rejected the key. Create a new one in Garmin Connect and paste it here."
        case .budgetSpent: "Paused for now. The rest of your history continues next time."
        case .rateLimited: "Garmin is limiting requests. Try again in a few minutes."
        case let .server(code): "Garmin returned an error (\(code)). Try again later."
        case .offline: "You're offline. Your synced data is still here."
        case .timedOut: "Garmin took too long to answer. Try again."
        case .unreadable: "Couldn't read Garmin's answer."
        }
    }
}
