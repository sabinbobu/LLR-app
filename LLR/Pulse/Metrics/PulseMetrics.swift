import Foundation

/// The derived numbers every Pulse screen and rule reads, computed once per archive change.
struct PulseMetrics: Equatable {
    struct Day: Equatable {
        let day: Int
        var load: PulseLoad.Day
        var hrv: PulseBaselines.Hrv
        var restingHrWeek: Double?
        var restingHrBaseline: Double?
        var stepsWeek: Double?
    }

    var days: [Day] = []
    /// Training impulse per activity id; nil heart rate means no entry.
    var sessionLoads: [String: Double] = [:]
    var maxHr: Double?

    subscript(day: Int) -> Day? {
        guard let first = days.first?.day, days.indices.contains(day - first) else { return nil }
        return days[day - first]
    }

    /// Whole history every time: the 42-day average needs months of run-up to be right.
    static func compute(_ archive: PulseArchive, today: Int, coefficients: PulseLoad.Coefficients = .male) -> PulseMetrics {
        let resting = archive.days.compactMapValues { $0.restingHr.map(Double.init) }
        let steps = archive.days.compactMapValues { $0.steps.map(Double.init) }
        let logHrv = archive.hrv.compactMapValues { row in row.lastNight.flatMap { $0 > 0 ? log($0) : nil } }
        let activities = archive.activities.values.sorted { $0.day < $1.day }
        guard let first = [archive.days.keys.min(), archive.hrv.keys.min(), activities.first?.day].compactMap({ $0 }).min(),
              first <= today else { return PulseMetrics() }

        var result = PulseMetrics()
        result.maxHr = maxHr(activities, before: today)
        var loads: PulseSeries = [:]
        for activity in activities where activity.day <= today {
            // The day's own resting rate, or a typical recent one if the watch was off that night.
            // Zero means no reading; as a resting rate it would inflate the load.
            guard let average = activity.averageHr, average > 0, let seconds = activity.seconds,
                  let rest = resting[activity.day] ?? PulseStats.median(PulseStats.window(resting, ending: activity.day - 1, days: 30)), rest > 0,
                  let max = maxHr(activities, before: activity.day),
                  let load = PulseLoad.trimp(minutes: seconds / 60, average: Double(average), resting: rest, max: max, coefficients)
            else { continue }
            result.sessionLoads[activity.id] = load
            loads[activity.day, default: 0] += load
        }
        result.days = PulseLoad.series(loads, from: first, through: today).map { load in
            let hr = PulseBaselines.restingHr(resting, on: load.day)
            return Day(day: load.day, load: load, hrv: PulseBaselines.hrvFromLogs(logHrv, on: load.day),
                       restingHrWeek: hr.week, restingHrBaseline: hr.baseline,
                       stepsWeek: PulseStats.rollingMean(steps, ending: load.day, days: 7, atLeast: 4))
        }
        return result
    }

    /// The highest heart rate the watch saw in the year up to that day.
    private static func maxHr(_ activities: [PulseActivity], before day: Int) -> Double? {
        activities.filter { $0.day > day - 365 && $0.day <= day }.compactMap(\.maxHr).max().map(Double.init)
    }
}
