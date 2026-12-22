import Foundation

extension PulseFacts {
    /// Tells the suggestions card when to compute again without building the facts, which reads every logged set.
    /// A sync counts when it starts and ends, not for each of its up to 135 blocks. An edited set doesn't show here:
    /// workouts are edited on other screens, and the card computes again whenever it comes back.
    @MainActor
    static func fingerprint(archive: PulseArchive, today: Int, isSyncing: Bool, workouts: [Workout], unit: WeightUnit) -> [AnyHashable] {
        [today, archive.lastSync, isSyncing, unit, workouts.map(\.endedAt)]
    }

    /// `workouts` are finished ones, any section; only gym sessions count as strength.
    @MainActor
    init(archive: PulseArchive, metrics: PulseMetrics, today: Int, workouts: [Workout], unit: WeightUnit = .kg) {
        self.init(today: today, archive: archive, metrics: metrics)
        self.unit = unit
        let gym = workouts.filter { $0.section == .gym && !$0.isRun && $0.endedAt != nil }
        // A session recorded by the watch but never logged here still happened; one in both counts once,
        // however many recordings it was split into, and Kineto stays Kineto.
        let logged = workouts.compactMap(\.pulseSession)
        let watchOnly = archive.activities.values.filter { activity in
            activity.isStrength && !logged.contains { PulseMatcher.overlap($0, activity) != nil }
        }
        strengthDays = gym.map { PulseDate.day(of: $0.startedAt) } + watchOnly.map(\.day)
        sets = gym.flatMap(\.recoveryEntries)

        let recent = PulseDate.date(today - 84)
        // On an assisted machine the number is help, so a higher "1RM" is not progress.
        let entries = gym.flatMap(\.exercises).filter { $0.exercise.map { !ExerciseProgress.isAssisted(name: $0.name) } ?? false }
        lifts = Dictionary(grouping: entries) { $0.exercise!.id }.values.map { entries in
            let sessions = entries.compactMap { entry in entry.workout.map { Session(date: $0.startedAt, sets: entry.completedSets.map(\.value)) } }
            return Lift(name: entries[0].exercise!.name,
                        recentSets: ExerciseProgress.working(sessions).filter { $0.date >= recent }.flatMap(\.sets).filter { $0.weightKg > 0 }.count,
                        points: ExerciseProgress.oneRepMaxSeries(sessions).map { (PulseDate.day(of: $0.date), $0.value) })
        }
    }
}
