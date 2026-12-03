import Foundation

extension ActiveWorkoutModel {
    func setProgression(_ rule: Progression.Rule?, range: ClosedRange<Int>?, for entry: WorkoutExercise) {
        entry.exercise?.setProgression(rule, range: range)
        retarget(entry)
    }

    func setProgressionStep(_ kg: Double?, for entry: WorkoutExercise) {
        entry.exercise?.progressionStepKg = kg
        retarget(entry)
    }

    /// Holds for the exercise from now on, and reshapes every set on this card, ticked ones too:
    /// a card mixing two types would show half its rows under the wrong header. Past workouts
    /// keep the shape they were logged in.
    func setTracking(_ tracking: TrackingType, for entry: WorkoutExercise) {
        guard let exercise = entry.exercise else { return }
        exercise.setTracking(tracking)
        let seconds = TrackingType.holdSeconds(in: history(for: exercise))
        for set in entry.sets {
            guard let value = tracking.shaped(set.value, holdSeconds: seconds) else { continue }
            set.weightKg = value.weightKg
            set.reps = value.reps
            set.durationSeconds = value.durationSeconds
        }
        syncLockScreen()
    }

    /// Re-targets only unticked sets: logged sets are history, whatever the rule says now.
    private func retarget(_ entry: WorkoutExercise) {
        guard let exercise = entry.exercise else { return }
        let history = history(for: exercise)
        for (index, set) in entry.orderedSets.enumerated() where set.completedAt == nil {
            guard let prefill = exercise.progressionPrefill(index: index, history: history, currentLast: nil),
                  let target = shaped(prefill, for: exercise)
            else { continue }
            set.weightKg = target.weightKg
            set.reps = target.reps
            if let seconds = target.durationSeconds { set.durationSeconds = seconds }
        }
        syncLockScreen()
    }
}
