import Foundation

enum PulseLoad {
    /// Banister's published exponents; the men's and women's fits differ.
    struct Coefficients: Equatable {
        let scale: Double
        let exponent: Double
        static let male = Coefficients(scale: 0.64, exponent: 1.92)
        static let female = Coefficients(scale: 0.86, exponent: 1.67)
    }

    /// Training impulse: minutes weighted by how far into your heart-rate reserve they were.
    static func trimp(minutes: Double, average: Double, resting: Double, max: Double, _ c: Coefficients = .male) -> Double? {
        guard max > resting, minutes > 0 else { return nil }
        let reserve = min(1, Swift.max(0, (average - resting) / (max - resting)))
        return minutes * reserve * c.scale * exp(c.exponent * reserve)
    }

    struct Day: Equatable {
        let day: Int
        let load: Double
        /// 7-day load ("fatigue") and 42-day load ("fitness"), exponentially weighted.
        let acute: Double
        let chronic: Double
        /// Fitness minus fatigue as you woke up, before today's session.
        let form: Double
        /// 7-day over 28-day load; nil until 28 days exist.
        let ratio: Double?
    }

    /// A day without a session is a real zero, so the series runs through every day.
    static func series(_ loads: PulseSeries, from first: Int, through last: Int) -> [Day] {
        guard first <= last else { return [] }
        func alpha(_ days: Double) -> Double { 1 - exp(-1 / days) }
        var week = 0.0, sixWeeks = 0.0, month = 0.0
        return (first...last).map { day in
            let load = loads[day] ?? 0
            let form = sixWeeks - week
            week += (load - week) * alpha(7)
            sixWeeks += (load - sixWeeks) * alpha(42)
            month += (load - month) * alpha(28)
            return Day(day: day, load: load, acute: week, chronic: sixWeeks, form: form,
                       ratio: day - first >= 27 && month > 0 ? week / month : nil)
        }
    }
}
