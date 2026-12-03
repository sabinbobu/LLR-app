import Foundation

/// What a set of an exercise records, chosen per exercise: a push-up is reps, a plank is time.
/// An exercise nobody has chosen for keeps the older rule, where the sets decide: a hold has a
/// duration, anything else is weight × reps.
enum TrackingType: String, CaseIterable, Identifiable {
    case weightReps, reps, duration

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weightReps: "Weight & Reps"
        case .reps: "Reps Only"
        case .duration: "Duration"
        }
    }

    var systemImage: String {
        switch self {
        case .weightReps: "dumbbell"
        case .reps: "number"
        case .duration: "stopwatch"
        }
    }

    /// A first hold with nothing logged before it.
    static let defaultHoldSeconds = 30

    /// Rewrites a set into this type, keeping whatever carries over: reps stay reps, a hold keeps
    /// its length. A blank prefill stays blank, except a timed set, which can start from `holdSeconds`.
    func shaped(_ value: SetValue?, holdSeconds: Int) -> SetValue? {
        guard var set = value else {
            return self == .duration ? SetValue(weightKg: 0, reps: 1, durationSeconds: holdSeconds) : nil
        }
        switch self {
        case .weightReps:
            set.durationSeconds = nil
        case .reps:
            set.weightKg = 0
            set.durationSeconds = nil
        case .duration:
            set.weightKg = 0
            // Ten push-up reps say nothing about a hold; one hold per set is the plank's shape.
            if set.durationSeconds == nil {
                set.reps = 1
                set.durationSeconds = holdSeconds
            }
        }
        return set
    }

    /// The newest hold logged, so switching back to Duration resumes where it was left.
    static func holdSeconds(in history: [Session]) -> Int {
        let newestFirst = history.sorted { $0.date > $1.date }.flatMap { $0.sets.reversed() }
        return newestFirst.first(where: { $0.durationSeconds != nil })?.durationSeconds ?? defaultHoldSeconds
    }

    /// The sets decide when they can, so a past session always reads the way it was logged. Reps
    /// Only also needs the choice: a bodyweight set looks the same as an unloaded weighted one.
    static func display(chosen: TrackingType?, sets: [SetValue]) -> TrackingType {
        guard !sets.isEmpty else { return chosen ?? .weightReps }
        if sets.allSatisfy({ $0.durationSeconds != nil }) { return .duration }
        if chosen == .reps, sets.allSatisfy({ $0.weightKg == 0 && $0.durationSeconds == nil }) { return .reps }
        return .weightReps
    }

    /// What an exercise nobody has chosen for logs as today, so an editor can show it honestly.
    static func automatic(muscleGroup: String, name: String) -> TrackingType {
        TimedWarmup.isTimedByDefault(muscleGroup: muscleGroup, name: name) ? .duration : .weightReps
    }
}

extension Exercise {
    /// nil = never chosen. Written only through `setTracking`, which keeps the progression rule valid.
    var tracking: TrackingType? { TrackingType(rawValue: trackingRaw) }

    /// A rule built for the other shape would misfire — double progression would add reps to a
    /// hold — so it goes rather than being silently ignored.
    func setTracking(_ tracking: TrackingType) {
        trackingRaw = tracking.rawValue
        let timeRule = progressionRuleRaw == Progression.Rule.time.rawValue
        if timeRule != (tracking == .duration) { setProgression(nil, range: nil) }
    }

    /// No choice made: the prefill stays as it was, so nobody's existing log changes format.
    /// History is only read when there is a choice to shape by.
    func shaped(_ prefill: SetValue?, history: @autoclosure () -> [Session]) -> SetValue? {
        guard let tracking else { return prefill }
        return tracking.shaped(prefill, holdSeconds: TrackingType.holdSeconds(in: history()))
    }
}

extension WorkoutExercise {
    var tracking: TrackingType { TrackingType.display(chosen: exercise?.tracking, sets: sets.map(\.value)) }
}
