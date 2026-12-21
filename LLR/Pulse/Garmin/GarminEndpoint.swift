import Foundation

/// Paths from Garmin's official Python client, as recorded in Garmin-mcp's `endpoints.ts`.
struct GarminEndpoint: Equatable {
    static let base = URL(string: "https://personal.connectapi.garmin.com")!
    static let tokenPath = "/personalapitoken-service/personal-api/personal-api-key/token"

    let path: String
    var query: [URLQueryItem] = []

    var url: URL {
        let url = Self.base.appending(path: path)
        // Appending an empty list leaves a trailing "?", which Garmin-mcp's working requests don't have.
        return query.isEmpty ? url : url.appending(queryItems: query)
    }

    static func dailySummaries(_ start: String, _ end: String) -> Self {
        .init(path: "/usersummary-service/v2/dailysummaries", query: range(start, end))
    }

    static func sleepSummaries(_ start: String, _ end: String) -> Self {
        .init(path: "/sleep-service/sleep/dailySleepSummariesByDate", query: range(start, end))
    }

    static func hrvSummaries(_ start: String, _ end: String) -> Self { .init(path: "/hrv-service/hrv/daily/\(start)/\(end)") }

    static func vo2max(_ start: String, _ end: String) -> Self {
        .init(path: "/metrics-service/metrics/maxmet/daily/\(start)/\(end)")
    }

    static func heartRate(_ date: String) -> Self {
        .init(path: "/wellness-service/wellness/dailyHeartRate", query: [.init(name: "date", value: date)])
    }

    static func activities(_ start: String, _ end: String, offset: Int, limit: Int) -> Self {
        .init(path: "/activitylist-service/activities/search/activities",
              query: [.init(name: "start", value: "\(offset)"), .init(name: "limit", value: "\(limit)")] + range(start, end))
    }

    private static func range(_ start: String, _ end: String) -> [URLQueryItem] {
        [.init(name: "startDate", value: start), .init(name: "endDate", value: end)]
    }
}
