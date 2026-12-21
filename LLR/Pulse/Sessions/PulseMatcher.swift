import Foundation

/// Decides which watch recording and which LLR workout are the same session.
enum PulseMatcher {
    struct Session: Equatable {
        let id: UUID
        let start: Date
        let end: Date
        let isRun: Bool
    }

    /// Workout id → activity. Strictly one-to-one, longest overlap first, so a recording is never
    /// credited to two workouts.
    static func match(_ sessions: [Session], _ activities: [PulseActivity]) -> [UUID: PulseActivity] {
        struct Pair { let session: Session; let activity: PulseActivity; let overlap: TimeInterval }
        var pairs: [Pair] = []
        for session in sessions {
            for activity in activities where activity.isRun == session.isRun {
                let overlap = min(session.end, activity.end).timeIntervalSince(max(session.start, activity.start))
                let shorter = min(session.end.timeIntervalSince(session.start), activity.end.timeIntervalSince(activity.start))
                // Half of the shorter one: people start the watch and the app minutes apart, but two
                // sessions that merely touch are two sessions.
                if shorter > 0, overlap >= shorter / 2 { pairs.append(Pair(session: session, activity: activity, overlap: overlap)) }
            }
        }
        var matched: [UUID: PulseActivity] = [:]
        var used: Set<String> = []
        for pair in pairs.sorted(by: { $0.overlap > $1.overlap }) where matched[pair.session.id] == nil && !used.contains(pair.activity.id) {
            matched[pair.session.id] = pair.activity
            used.insert(pair.activity.id)
        }
        return matched
    }
}

extension PulseActivity {
    /// Garmin has many kinds of run ("trail_running", "treadmill_running").
    var isRun: Bool { type?.contains("running") ?? false }
    var isStrength: Bool { type?.contains("strength") ?? false }
}

extension Workout {
    /// nil until it is finished: an open workout has no end to compare.
    var pulseSession: PulseMatcher.Session? {
        endedAt.map { PulseMatcher.Session(id: id, start: startedAt, end: $0, isRun: isRun) }
    }
}
