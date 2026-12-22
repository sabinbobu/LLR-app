import Foundation

enum PulseRange: String, CaseIterable, Identifiable {
    case week = "7D", month = "30D", quarter = "90D", year = "1Y"
    var id: String { rawValue }

    var days: Int {
        switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .year: 364
        }
    }

    /// A year of daily marks is under a point each on a phone, so it is drawn by week.
    var isWeekly: Bool { self == .year }
}

/// Chart-ready points. Each measure uses the fields that fit it: `average` is the smoothed line,
/// `low`/`high` the usual band, `usual` a baseline (for load, the 42-day average).
struct PulseTrendPoint: Equatable, Identifiable {
    let day: Int
    var value: Double?
    var average: Double?
    var low: Double?
    var high: Double?
    var usual: Double?
    /// Changes after every gap in `average`, so a chart can break the line there.
    var run = 0
    /// The same for `low`/`high` and for `usual`, which go missing on other days than `average`.
    var bandRun = 0
    var usualRun = 0
    var id: Int { day }
}

struct PulseSleepPoint: Equatable, Identifiable {
    let day: Int
    var minutes: Double?
    var deep: Double?
    var rem: Double?
    var light: Double?
    var awake: Double?
    var id: Int { day }
}

enum PulseTrend {
    static func points(_ kind: PulseSummary.Kind, archive: PulseArchive, metrics: PulseMetrics, today: Int, range: PulseRange) -> [PulseTrendPoint] {
        let daily = days(today, range).map { day -> PulseTrendPoint in
            let row = metrics[day]
            var point = PulseTrendPoint(day: day)
            switch kind {
            case .hrv:
                point.value = archive.hrv[day]?.lastNight
                (point.average, point.low, point.high) = (row?.hrv.week, row?.hrv.low, row?.hrv.high)
            case .restingHr:
                point.value = archive.days[day]?.restingHr.map(Double.init)
                (point.average, point.usual) = (row?.restingHrWeek, row?.restingHrBaseline)
            case .sleep:
                point.value = archive.nights[day]?.minutes
            case .load:
                (point.value, point.average, point.usual) = (row?.load.load, row?.load.acute, row?.load.chronic)
            }
            return point
        }
        var points = range.isWeekly ? weekly(daily) { week, members in
            var point = PulseTrendPoint(day: week)
            let values = members.compactMap(\.value)
            // Load adds up over a week; everything else is a level.
            point.value = kind == .load && !values.isEmpty ? values.reduce(0, +) : PulseStats.mean(values)
            point.average = PulseStats.mean(members.compactMap(\.average))
            point.low = PulseStats.mean(members.compactMap(\.low))
            point.high = PulseStats.mean(members.compactMap(\.high))
            point.usual = PulseStats.mean(members.compactMap(\.usual))
            return point
        } : daily
        var run = 0, bandRun = 0, usualRun = 0
        for index in points.indices {
            if points[index].average == nil { run += 1 }
            if points[index].low == nil || points[index].high == nil { bandRun += 1 }
            if points[index].usual == nil { usualRun += 1 }
            points[index].run = run
            points[index].bandRun = bandRun
            points[index].usualRun = usualRun
        }
        return points
    }

    /// What the readout calls a mark. The current week isn't over, and its smaller total would
    /// otherwise read as a drop.
    static func when(_ day: Int, range: PulseRange, today: Int) -> String {
        if range.isWeekly, day == PulseDate.monday(of: today) { return "This week so far" }
        let date = PulseDate.date(day).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return range.isWeekly ? "Week of \(date)" : date
    }

    static func sleep(_ archive: PulseArchive, today: Int, range: PulseRange) -> [PulseSleepPoint] {
        let daily = days(today, range).map { day in
            let night = archive.nights[day]
            return PulseSleepPoint(day: day, minutes: night?.minutes, deep: night?.deep, rem: night?.rem, light: night?.light, awake: night?.awake)
        }
        guard range.isWeekly else { return daily }
        return weekly(daily) { week, members in
            PulseSleepPoint(day: week, minutes: PulseStats.mean(members.compactMap(\.minutes)), deep: PulseStats.mean(members.compactMap(\.deep)),
                            rem: PulseStats.mean(members.compactMap(\.rem)), light: PulseStats.mean(members.compactMap(\.light)),
                            awake: PulseStats.mean(members.compactMap(\.awake)))
        }
    }

    /// The last VO2 max estimate of each week over the past year, so the newest mark is the figure the tab shows.
    /// Weeks without one are left out: an estimate stands until the next.
    static func vo2(_ archive: PulseArchive, today: Int) -> [PulseVo2] {
        let year = archive.vo2.filter { $0.day > today - PulseRange.year.days }
        return Dictionary(year.map { (PulseDate.monday(of: $0.day), $0) }) { $1 }.values.sorted { $0.day < $1.day }
    }

    private static func days(_ today: Int, _ range: PulseRange) -> ClosedRange<Int> {
        let first = today - range.days + 1
        // From a Monday, so the first weekly mark isn't a part-week that looks like a drop.
        return (range.isWeekly ? PulseDate.monday(of: first) : first)...today
    }

    private static func weekly<T: Identifiable, P>(_ daily: [T], _ combine: (Int, [T]) -> P) -> [P] where T.ID == Int {
        Dictionary(grouping: daily) { PulseDate.monday(of: $0.id) }.sorted { $0.key < $1.key }.map { combine($0.key, $0.value) }
    }
}
