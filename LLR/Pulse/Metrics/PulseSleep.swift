import Foundation

/// Clock times wrap at midnight, so averages and spreads are taken around the clock face:
/// 23:30 and 00:30 are an hour apart, not 23.
enum PulseSleep {
    private static let minutesPerDay = 1440.0

    static func spread(_ minutes: [Double]) -> Double? {
        guard minutes.count >= 2 else { return nil }
        let r = resultant(minutes).length
        return r >= 1 ? 0 : (-2 * log(r)).squareRoot() * minutesPerDay / (2 * .pi)
    }

    /// Minutes from midnight, −720 to 720.
    static func meanTime(_ minutes: [Double]) -> Double? {
        guard !minutes.isEmpty else { return nil }
        return resultant(minutes).angle * minutesPerDay / (2 * .pi)
    }

    static func difference(_ a: Double, _ b: Double) -> Double {
        let d = (a - b).truncatingRemainder(dividingBy: minutesPerDay)
        let positive = d < 0 ? d + minutesPerDay : d
        return positive > minutesPerDay / 2 ? positive - minutesPerDay : positive
    }

    /// How much later the middle of your sleep falls on weekends ("social jet lag").
    static func weekendShift(_ nights: [(day: Int, bedtime: Double, wake: Double)]) -> Double? {
        func middles(weekend: Bool) -> [Double] {
            nights.filter { (PulseDate.weekday($0.day) >= 5) == weekend }
                .map { $0.bedtime + difference($0.wake, $0.bedtime) / 2 }
        }
        guard let late = meanTime(middles(weekend: true)), let usual = meanTime(middles(weekend: false)) else { return nil }
        return difference(late, usual)
    }

    private static func resultant(_ minutes: [Double]) -> (length: Double, angle: Double) {
        let angles = minutes.map { 2 * Double.pi * $0 / minutesPerDay }
        let x = angles.reduce(0) { $0 + cos($1) } / Double(angles.count)
        let y = angles.reduce(0) { $0 + sin($1) } / Double(angles.count)
        return (hypot(x, y), atan2(y, x))
    }
}
