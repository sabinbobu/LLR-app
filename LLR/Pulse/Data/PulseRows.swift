import Foundation

// Every measurement is optional: a watch left on the table is a gap, never a zero.

struct PulseDay: Codable, Equatable {
    let day: Int
    var steps: Int?
    var moderateMinutes: Int?
    var vigorousMinutes: Int?
    var restingHr: Int?
    var stress: Int?
    var batteryHigh: Int?
    var batteryLow: Int?
    var activeKcal: Int?
}

/// Filed under the morning you woke up.
struct PulseNight: Codable, Equatable {
    let day: Int
    let start: Date
    var end: Date?
    var minutes: Double?
    var deep: Double?
    var light: Double?
    var rem: Double?
    var awake: Double?
    var score: Int?
    var respiration: Double?
    /// Minutes from local midnight of the wake date; negative before midnight.
    var bedtime: Double?
    var wake: Double?
}

struct PulseHrv: Codable, Equatable {
    let day: Int
    var lastNight: Double?
    var weekly: Double?
    var garminLow: Double?
    var garminHigh: Double?
    var status: String?
}

struct PulseActivity: Codable, Equatable, Identifiable {
    let id: String
    let day: Int
    let start: Date
    var type: String?
    var name: String?
    var seconds: Double?
    var metres: Double?
    var averageHr: Int?
    var maxHr: Int?
    var kcal: Int?
    /// Seconds in heart-rate zones 1–5.
    var zones: [Double?]?

    var end: Date { start.addingTimeInterval(seconds ?? 0) }
}

struct PulseHeartSample: Equatable {
    let time: Date
    let bpm: Int

    /// One number per sample, changing after every gap, so a chart can break the line there. Samples
    /// come about every two minutes, so more than five apart means the watch was off.
    static func runs(_ samples: [PulseHeartSample]) -> [Int] {
        var run = 0
        return samples.indices.map { index in
            if index > 0, samples[index].time.timeIntervalSince(samples[index - 1].time) > 300 { run += 1 }
            return run
        }
    }
}

struct PulseVo2: Codable, Equatable, Identifiable {
    let day: Int
    let sport: String
    let value: Double
    var id: Int { day }
    /// One decimal, because a whole number would hide most changes.
    var text: String { value.formatted(.number.precision(.fractionLength(1))) }
}
