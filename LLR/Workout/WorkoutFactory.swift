import Foundation
import SwiftData

enum WorkoutFactory {
    /// A past-workout log is created up front and autosaved, so one interrupted before Save (app
    /// killed) would linger as an empty entry in history. Same rule as Finish: nothing ticked, no
    /// workout — unless it's a Kineto check-in that recorded pain: stopping early because it hurt
    /// is the most important thing that session captured.
    static func removeEmptyHistory(in context: ModelContext) {
        let finished = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }))) ?? []
        for workout in finished where workout.completedSets.isEmpty && !workout.hasPainRecorded && !workout.isRun {
            context.delete(workout)
        }
        try? context.save()
    }

    /// The workout is persisted immediately so a crash or app kill mid-session loses nothing.
    static func start(copying source: Workout?, in context: ModelContext) -> Workout {
        let workout = Workout()
        workout.section = source?.section ?? .gym
        workout.category = source?.category ?? .none
        context.insert(workout)
        for (index, sourceEntry) in (source?.orderedExercises ?? []).enumerated() {
            guard let exercise = sourceEntry.exercise else { continue }
            let entry = WorkoutExercise(order: index)
            context.insert(entry)
            entry.exercise = exercise
            entry.supersetGroup = sourceEntry.supersetGroup
            workout.exercises.append(entry)
            for (setIndex, sourceSet) in sourceEntry.completedSets.enumerated() {
                let value = shaped(sourceSet.value, exercise: exercise, in: workout)
                let set = SetEntry(order: setIndex, weightKg: value.weightKg, reps: value.reps)
                set.kind = value.kind
                set.durationSeconds = value.durationSeconds
                context.insert(set)
                entry.sets.append(set)
            }
        }
        try? context.save()
        return workout
    }

    /// One exercise of whatever plan a workout starts from: a saved routine or a library day.
    struct PlannedExercise {
        let exercise: Exercise
        let restSeconds: Int?
        let sets: [PlannedSet]
        var supersetGroup: Int? = nil
    }

    static func start(routine: Routine, in context: ModelContext) -> Workout {
        let plan = routine.orderedExercises.compactMap { entry in
            entry.exercise.map { exercise in
                PlannedExercise(
                    exercise: exercise,
                    restSeconds: entry.restSeconds,
                    sets: entry.orderedSets.map {
                        PlannedSet(weightKg: $0.weightKg, reps: $0.reps, kind: $0.kind, durationSeconds: $0.durationSeconds)
                    },
                    supersetGroup: entry.supersetGroup
                )
            }
        }
        return start(plan, named: routine.name, section: routine.section, category: routine.category, in: context)
    }

    /// A Kineto session's pain check-in, recorded before the first set exists. Back and leg are
    /// scored separately, matching the check-out fields.
    static func start(routine: Routine, backPainBefore: Int?, legPainBefore: Int?, in context: ModelContext) -> Workout {
        let workout = start(routine: routine, in: context)
        workout.backPainBefore = backPainBefore
        workout.legPainBefore = legPainBefore
        try? context.save()
        return workout
    }

    /// A planned weight/reps is used as-is; a blank one falls back to this session's progression
    /// target (or last session's value when no rep range is set), same rule as mid-workout
    /// prefill — "leave it blank to workout on the go". The workout takes the plan's name so
    /// history reads "Push Day" rather than "Evening Workout".
    static func start(_ plan: [PlannedExercise], named name: String, section: WorkoutSection = .gym, category: SessionCategory = .none, in context: ModelContext) -> Workout {
        let workout = Workout()
        workout.name = name
        workout.section = section
        workout.category = category
        context.insert(workout)
        for (order, planned) in plan.enumerated() {
            let exercise = planned.exercise
            let entry = WorkoutExercise(order: order)
            context.insert(entry)
            entry.exercise = exercise
            entry.supersetGroup = planned.supersetGroup
            workout.exercises.append(entry)
            // Only a gym plan's rest becomes the exercise's shared default; a Kineto routine's
            // rest must never leak into the same exercise's gym rest timer.
            if let restSeconds = planned.restSeconds, section == .gym {
                exercise.restSeconds = restSeconds
            }

            let history = exercise.sessions(excluding: workout, section: section)
            let count = max(planned.sets.count, 1)
            for index in 0..<count {
                let plan = index < planned.sets.count ? planned.sets[index] : nil
                // A plan written before the exercise was timed has reps but no hold; pairing them with
                // history's seconds would ask for 12 × 60 s planks, so its numbers give way to history.
                let isStale = section == .gym && exercise.tracking == .duration && plan?.durationSeconds == nil
                let numbers = isStale ? nil : plan
                let fallback = exercise.progressionPrefill(index: index, history: history, currentLast: nil)
                let value = shaped(SetValue(
                    weightKg: numbers?.weightKg ?? fallback?.weightKg ?? 0,
                    reps: numbers?.reps ?? fallback?.reps ?? 0,
                    kind: plan?.kind ?? fallback?.kind ?? .normal,
                    durationSeconds: numbers?.durationSeconds ?? fallback?.durationSeconds
                ), exercise: exercise, in: workout)
                let set = SetEntry(order: index, weightKg: value.weightKg, reps: value.reps)
                set.kind = value.kind
                set.durationSeconds = value.durationSeconds
                context.insert(set)
                entry.sets.append(set)
            }
        }
        try? context.save()
        return workout
    }

    /// A routine or past workout written before the exercise's type was chosen still starts in
    /// that type. Gym only, like `ActiveWorkoutModel.shaped`: a Kineto dose stays as prescribed.
    private static func shaped(_ value: SetValue, exercise: Exercise, in workout: Workout) -> SetValue {
        guard workout.section == .gym else { return value }
        return exercise.shaped(value, history: exercise.sessions(excluding: workout, section: .gym)) ?? value
    }
}
