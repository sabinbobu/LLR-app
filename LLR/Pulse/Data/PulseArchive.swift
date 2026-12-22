import Foundation

enum PulseStream: String, CaseIterable, Codable {
    case days, nights, hrv, activities, vo2

    static let blockLength = 28
    /// A settled block is never asked for again, so a watch synced later than this leaves a permanent gap. Garmin also
    /// recomputes sleep after the day ends. The price is about five more requests per sync for half of each month.
    static let settleDays = 14

    static func block(of day: Int) -> Int { day / blockLength }
    static func range(ofBlock block: Int) -> ClosedRange<Int> { block * blockLength...(block + 1) * blockLength - 1 }
    static func canSettle(_ block: Int, today: Int) -> Bool { today > range(ofBlock: block).upperBound + settleDays }
}

/// Everything parsed from Garmin. Small enough (two years is a few hundred KB) to keep in memory whole.
struct PulseArchive: Codable, Equatable {
    var parserVersion = PulseParser.version
    var days: [Int: PulseDay] = [:]
    var nights: [Int: PulseNight] = [:]
    var hrv: [Int: PulseHrv] = [:]
    var activities: [String: PulseActivity] = [:]
    var vo2: [PulseVo2] = []
    /// Blocks that will not change any more, per stream.
    var settled: [String: Set<Int>] = [:]
    var lastSync: Date?

    var isEmpty: Bool { days.isEmpty && nights.isEmpty && hrv.isEmpty && activities.isEmpty }

    func isSettled(_ stream: PulseStream, _ block: Int) -> Bool { settled[stream.rawValue]?.contains(block) ?? false }

    /// Replaces the stream's rows inside `range`, so an activity deleted in Garmin Connect goes here too.
    mutating func replace(_ stream: PulseStream, in range: ClosedRange<Int>, with bodies: [Data]) {
        switch stream {
        case .days:
            days = days.filter { !range.contains($0.key) }
            for row in bodies.flatMap(PulseParser.days) { days[row.day] = row }
        case .nights:
            nights = nights.filter { !range.contains($0.key) }
            for row in bodies.flatMap(PulseParser.nights) { nights[row.day] = row }
        case .hrv:
            hrv = hrv.filter { !range.contains($0.key) }
            for row in bodies.flatMap(PulseParser.hrv) { hrv[row.day] = row }
        case .activities:
            activities = activities.filter { !range.contains($0.value.day) }
            for row in bodies.flatMap(PulseParser.activities) { activities[row.id] = row }
        case .vo2:
            vo2 = (vo2.filter { !range.contains($0.day) } + bodies.flatMap(PulseParser.vo2)).sorted { $0.day < $1.day }
        }
    }
}
