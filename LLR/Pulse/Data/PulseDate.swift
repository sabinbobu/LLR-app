import Foundation

/// Garmin keys everything by local calendar date ("2026-12-21"). Days since 1970 make that arithmetic
/// exact: no time zone or DST change can move a night to another day.
enum PulseDate {
    static func number(_ text: String) -> Int? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard text.utf8.count == 10, parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              let date = utc.date(from: DateComponents(year: y, month: m, day: d)) else { return nil }
        let day = Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
        // Calendar rolls "2026-02-31" over to March; a date that doesn't round-trip isn't one.
        return string(day) == text ? day : nil
    }

    static func string(_ day: Int) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(day) * 86_400))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func day(of date: Date, in zone: TimeZone = .current) -> Int {
        Int(((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86_400).rounded(.down))
    }

    /// Midnight of that date on this device, for chart axes and labels.
    static func date(_ day: Int, in zone: TimeZone = .current) -> Date {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = zone
        let c = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(day) * 86_400))
        return local.date(from: c) ?? Date(timeIntervalSince1970: Double(day) * 86_400)
    }

    /// Monday = 0. Day 0 (1970-01-01) was a Thursday.
    static func weekday(_ day: Int) -> Int { ((day + 3) % 7 + 7) % 7 }
    static func monday(of day: Int) -> Int { day - weekday(day) }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
