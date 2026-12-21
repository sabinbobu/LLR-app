import Foundation

/// Values by day number; a missing day is absent, never zero.
typealias PulseSeries = [Int: Double]

enum PulseStats {
    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Sample standard deviation (n − 1).
    static func sd(_ values: [Double]) -> Double? {
        guard values.count >= 2, let m = mean(values) else { return nil }
        return (values.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(values.count - 1)).squareRoot()
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted(), mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    /// The values that exist in the `days` days ending on `end`.
    static func window(_ series: PulseSeries, ending end: Int, days: Int) -> [Double] {
        (0..<days).compactMap { series[end - $0] }
    }

    static func rollingMean(_ series: PulseSeries, ending end: Int, days: Int, atLeast: Int) -> Double? {
        let values = window(series, ending: end, days: days)
        return values.count >= atLeast ? mean(values) : nil
    }
}
