import Foundation

/// Your normal, from your own recent history.
enum PulseBaselines {
    /// Fewer nights than this and "normal" would be guesswork.
    static let minimumDays = 21

    struct Hrv: Equatable {
        /// 7-day average and usual band, in ms.
        var week: Double?
        var low: Double?
        var high: Double?
    }

    /// The band is mean ± 0.5 SD of ln(HRV) over the previous 60 nights: HRV is skewed, its logarithm
    /// roughly isn't. Values come back in ms.
    static func hrv(_ hrv: PulseSeries, on day: Int) -> Hrv {
        let logs = hrv.filter { $0.value > 0 }.mapValues { log($0) }
        return hrvFromLogs(logs, on: day)
    }

    static func hrvFromLogs(_ logs: PulseSeries, on day: Int) -> Hrv {
        let previous = PulseStats.window(logs, ending: day - 1, days: 60)
        var result = Hrv(week: PulseStats.rollingMean(logs, ending: day, days: 7, atLeast: 4).map { exp($0) })
        if previous.count >= minimumDays, let mean = PulseStats.mean(previous), let sd = PulseStats.sd(previous) {
            result.low = exp(mean - 0.5 * sd)
            result.high = exp(mean + 0.5 * sd)
        }
        return result
    }

    /// This week's resting heart rate against the 30 days before it.
    static func restingHr(_ series: PulseSeries, on day: Int) -> (week: Double?, baseline: Double?) {
        let previous = PulseStats.window(series, ending: day - 7, days: 30)
        return (PulseStats.rollingMean(series, ending: day, days: 7, atLeast: 4),
                previous.count >= minimumDays ? PulseStats.mean(previous) : nil)
    }
}
