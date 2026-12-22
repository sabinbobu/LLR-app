import Foundation

/// Decides which watch recording and which LLR workout are the same session.
enum PulseMatcher {
    struct Session: Equatable {
        let id: UUID
        let start: Date
        let end: Date
        let isRun: Bool
    }

    /// Workout id → activity. Strictly one-to-one, so a recording is never credited to two workouts.
    /// A strength recording goes first, because a workout left open also overlaps the walk after it;
    /// then the longest overlap, and the nearer start when those are equal.
    static func match(_ sessions: [Session], _ activities: [PulseActivity]) -> [UUID: PulseActivity] {
        struct Pair {
            let session: Session, activity: PulseActivity, overlap: TimeInterval
            var rank: (Int, TimeInterval, TimeInterval, String) {
                (activity.isStrength ? 0 : 1, -overlap, abs(session.start.timeIntervalSince(activity.start)), activity.id)
            }
        }
        var pairs: [Pair] = []
        for session in sessions {
            for activity in activities {
                if let seconds = overlap(session, activity) { pairs.append(Pair(session: session, activity: activity, overlap: seconds)) }
            }
        }
        var matched: [UUID: PulseActivity] = [:]
        var used: Set<String> = []
        for pair in pairs.sorted(by: { $0.rank < $1.rank }) where matched[pair.session.id] == nil && !used.contains(pair.activity.id) {
            matched[pair.session.id] = pair.activity
            used.insert(pair.activity.id)
        }
        return matched
    }

    /// Seconds in common when the two are the same session, nil when they are not.
    static func overlap(_ session: Session, _ activity: PulseActivity) -> TimeInterval? {
        guard activity.isRun == session.isRun else { return nil }
        let overlap = min(session.end, activity.end).timeIntervalSince(max(session.start, activity.start))
        let shorter = min(session.end.timeIntervalSince(session.start), activity.end.timeIntervalSince(activity.start))
        // Half of the shorter one: people start the watch and the app minutes apart, but two
        // sessions that merely touch are two sessions.
        return shorter > 0 && overlap >= shorter / 2 ? overlap : nil
    }
}

extension PulseActivity {
    /// Garmin has many kinds of run ("trail_running", "treadmill_running"); some end in "_run" instead.
    var isRun: Bool { type.map { $0.contains("running") || $0.hasSuffix("_run") } ?? false }
    var isStrength: Bool { type?.contains("strength") ?? false }
}

extension Workout {
    /// nil until it is finished: an open workout has no end to compare.
    var pulseSession: PulseMatcher.Session? {
        endedAt.map { PulseMatcher.Session(id: id, start: startedAt, end: $0, isRun: isRun) }
    }
}
