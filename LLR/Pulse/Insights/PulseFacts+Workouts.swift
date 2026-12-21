import Foundation

extension PulseFacts {
    /// `workouts` are finished ones, any section; only gym sessions count as strength.
    @MainActor
    init(archive: PulseArchive, metrics: PulseMetrics, today: Int, workouts: [Workout], unit: WeightUnit = .kg) {
        self.init(today: today, archive: archive, metrics: metrics)
        self.unit = unit
        let gym = workouts.filter { $0.section == .gym && !$0.isRun && $0.endedAt != nil }
        // A session recorded by the watch but never logged here still happened; one in both counts once.
        let matched = Set(PulseMatcher.match(gym.compactMap(\.pulseSession), Array(archive.activities.values)).values.map(\.id))
        let watchOnly = archive.activities.values.filter { $0.isStrength && !matched.contains($0.id) }
        strengthDays = gym.map { PulseDate.day(of: $0.startedAt) } + watchOnly.map(\.day)
        sets = gym.flatMap(\.recoveryEntries)

        let recent = PulseDate.date(today - 84)
        lifts = Dictionary(grouping: gym.flatMap(\.exercises).filter { $0.exercise != nil }) { $0.exercise!.id }.values.map { entries in
            let sessions = entries.compactMap { entry in entry.workout.map { Session(date: $0.startedAt, sets: entry.completedSets.map(\.value)) } }
            return Lift(name: entries[0].exercise!.name,
                        recentSets: ExerciseProgress.working(sessions).filter { $0.date >= recent }.reduce(0) { $0 + $1.sets.count },
                        points: ExerciseProgress.oneRepMaxSeries(sessions).map { (PulseDate.day(of: $0.date), $0.value) })
        }
    }
}
