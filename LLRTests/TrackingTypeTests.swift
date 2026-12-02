import SwiftData
import XCTest
@testable import LLR

@MainActor
final class TrackingTypeTests: XCTestCase {
    // MARK: Shaping a set

    func testRepsOnlyDropsLoadAndKeepsRepsKindAndEffort() {
        let set = SetValue(weightKg: 20, reps: 12, kind: .failure, rir: 0)
        XCTAssertEqual(TrackingType.reps.shaped(set, holdSeconds: 30), SetValue(weightKg: 0, reps: 12, kind: .failure, rir: 0))
    }

    func testDurationTurnsARepSetIntoOneHoldOfTheGivenLength() {
        XCTAssertEqual(
            TrackingType.duration.shaped(SetValue(weightKg: 10, reps: 15), holdSeconds: 45),
            SetValue(weightKg: 0, reps: 1, durationSeconds: 45)
        )
    }

    func testDurationKeepsAHoldItAlreadyHas() {
        let hold = SetValue(weightKg: 0, reps: 5, durationSeconds: 15)
        XCTAssertEqual(TrackingType.duration.shaped(hold, holdSeconds: 45), hold)
    }

    func testWeightAndRepsDropsTheHold() {
        XCTAssertEqual(
            TrackingType.weightReps.shaped(SetValue(weightKg: 0, reps: 1, durationSeconds: 60), holdSeconds: 30),
            SetValue(weightKg: 0, reps: 1)
        )
    }

    func testABlankPrefillStaysBlankUnlessTimed() {
        XCTAssertNil(TrackingType.weightReps.shaped(nil, holdSeconds: 30))
        XCTAssertNil(TrackingType.reps.shaped(nil, holdSeconds: 30))
        XCTAssertEqual(TrackingType.duration.shaped(nil, holdSeconds: 30), SetValue(weightKg: 0, reps: 1, durationSeconds: 30))
    }

    func testHoldSecondsIsTheNewestSessionsLastHold() {
        let history = [
            Session(date: Date(timeIntervalSince1970: 3), sets: [SetValue(weightKg: 0, reps: 10)]),
            Session(date: Date(timeIntervalSince1970: 1), sets: [SetValue(weightKg: 0, reps: 1, durationSeconds: 40)]),
            Session(date: Date(timeIntervalSince1970: 2), sets: [
                SetValue(weightKg: 0, reps: 1, durationSeconds: 50),
                SetValue(weightKg: 0, reps: 1, durationSeconds: 55),
            ]),
        ]
        XCTAssertEqual(TrackingType.holdSeconds(in: history), 55)
        XCTAssertEqual(TrackingType.holdSeconds(in: []), TrackingType.defaultHoldSeconds)
    }

    // MARK: How a card renders

    func testHoldsRenderAsDurationWhateverWasChosen() {
        let holds = [SetValue(weightKg: 0, reps: 1, durationSeconds: 30)]
        XCTAssertEqual(TrackingType.display(chosen: nil, sets: holds), .duration)
        XCTAssertEqual(TrackingType.display(chosen: .reps, sets: holds), .duration)
    }

    func testRepsOnlyNeedsTheChoiceAndNoLoad() {
        let bodyweight = [SetValue(weightKg: 0, reps: 15)]
        XCTAssertEqual(TrackingType.display(chosen: .reps, sets: bodyweight), .reps)
        XCTAssertEqual(TrackingType.display(chosen: nil, sets: bodyweight), .weightReps)
        // A session logged with a vest before the switch still shows its weight.
        XCTAssertEqual(TrackingType.display(chosen: .reps, sets: [SetValue(weightKg: 10, reps: 15)]), .weightReps)
    }

    func testMixedOrEmptyCards() {
        let mixed = [SetValue(weightKg: 0, reps: 1, durationSeconds: 30), SetValue(weightKg: 20, reps: 8)]
        XCTAssertEqual(TrackingType.display(chosen: .duration, sets: mixed), .weightReps)
        XCTAssertEqual(TrackingType.display(chosen: .duration, sets: []), .duration)
        XCTAssertEqual(TrackingType.display(chosen: nil, sets: []), .weightReps)
    }

    func testAutomaticMatchesTheTimedWarmupDefault() {
        XCTAssertEqual(TrackingType.automatic(muscleGroup: "Cardio", name: "Rowing"), .duration)
        XCTAssertEqual(TrackingType.automatic(muscleGroup: "Hamstrings", name: "Hamstring Stretch"), .duration)
        XCTAssertEqual(TrackingType.automatic(muscleGroup: "Chest", name: "Push Up"), .weightReps)
    }

    func testRepsOnlySetsReadAsRepsInSharedText() {
        let text = WorkoutText.make(
            title: "Push", date: Date(timeIntervalSince1970: 0), duration: 600, volumeKg: 0, unit: .kg, notes: "",
            entries: [.init(name: "Push Up", sets: [.init(kind: .normal, weightKg: 0, reps: 15, durationSeconds: nil)])]
        )
        XCTAssertTrue(text.contains("Push Up\n15 reps"))
    }

    // MARK: Choosing a type in a workout

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Exercise.self, Workout.self, WorkoutExercise.self, SetEntry.self,
            Routine.self, RoutineExercise.self, RoutineSetPlan.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    /// A finished gym session a week ago with these sets ticked.
    private func logPast(_ exercise: Exercise, sets: [SetValue], in context: ModelContext) {
        let past = Workout(startedAt: .now.addingTimeInterval(-7 * 86_400))
        past.endedAt = past.startedAt.addingTimeInterval(3_600)
        context.insert(past)
        let entry = WorkoutExercise(order: 0)
        context.insert(entry)
        entry.exercise = exercise
        past.exercises.append(entry)
        for (index, value) in sets.enumerated() {
            let set = SetEntry(order: index, weightKg: value.weightKg, reps: value.reps)
            set.durationSeconds = value.durationSeconds
            set.completedAt = past.startedAt
            context.insert(set)
            entry.sets.append(set)
        }
    }

    private func start(_ section: WorkoutSection = .gym, in context: ModelContext) -> ActiveWorkoutModel {
        let workout = Workout()
        workout.section = section
        context.insert(workout)
        // History mode keeps the Lock Screen out of a unit test.
        return ActiveWorkoutModel(workout: workout, isHistory: true)
    }

    func testRepsOnlyClearsTheCardAndEveryLaterAdd() throws {
        let context = try makeContext()
        let pushUp = Exercise(name: "Push Up", muscleGroup: "Chest")
        context.insert(pushUp)
        logPast(pushUp, sets: [SetValue(weightKg: 10, reps: 12)], in: context)
        let model = start(in: context)

        model.add(pushUp)
        let first = try XCTUnwrap(model.workout.orderedExercises.first)
        model.setTracking(.reps, for: first)
        XCTAssertEqual(first.orderedSets.map(\.value), [SetValue(weightKg: 0, reps: 12)])
        XCTAssertEqual(first.tracking, .reps)

        // Last session's 10 kg is still in history; a new card must not bring it back.
        model.add(pushUp)
        let second = try XCTUnwrap(model.workout.orderedExercises.last)
        XCTAssertEqual(second.orderedSets.map(\.value), [SetValue(weightKg: 0, reps: 12)])
    }

    func testDurationGivesHoldsAndDropsARepRule() throws {
        let context = try makeContext()
        let plank = Exercise(name: "Plank", muscleGroup: "Abdominals")
        context.insert(plank)
        plank.setProgression(.double, range: 8...12)
        let model = start(in: context)

        model.add(plank)
        let entry = try XCTUnwrap(model.workout.orderedExercises.first)
        model.setTracking(.duration, for: entry)
        XCTAssertEqual(entry.orderedSets.map(\.value), [SetValue(weightKg: 0, reps: 1, durationSeconds: TrackingType.defaultHoldSeconds)])
        XCTAssertEqual(entry.tracking, .duration)
        XCTAssertNil(plank.repRange)
        XCTAssertNil(plank.progression(unit: .kg))
    }

    func testARoutineStartsInTheChosenType() throws {
        let context = try makeContext()
        let plank = Exercise(name: "Plank", muscleGroup: "Abdominals")
        context.insert(plank)
        plank.setTracking(.duration)
        logPast(plank, sets: [SetValue(weightKg: 0, reps: 1, durationSeconds: 75)], in: context)

        let workout = WorkoutFactory.start(
            [.init(exercise: plank, restSeconds: nil, sets: [PlannedSet(weightKg: 10, reps: 12)])], named: "Core", in: context
        )
        let sets = workout.orderedExercises.first?.orderedSets.map(\.value)
        XCTAssertEqual(sets, [SetValue(weightKg: 0, reps: 1, durationSeconds: 75)])
    }

    func testKinetoDoseIgnoresTheGymChoice() throws {
        let context = try makeContext()
        let birdDog = Exercise(name: "Bird Dog", muscleGroup: "Lower Back")
        context.insert(birdDog)
        birdDog.setTracking(.reps)
        let model = start(.kineto, in: context)

        model.add(birdDog, level: KinetoCatalog.Level(label: "Level 1", sets: 2, reps: 5, durationSeconds: 15, notes: nil))
        let sets = model.workout.orderedExercises.first?.orderedSets.map(\.value)
        XCTAssertEqual(sets, Array(repeating: SetValue(weightKg: 0, reps: 5, durationSeconds: 15), count: 2))
    }

    func testNoChoiceLeavesPrefillAlone() throws {
        let context = try makeContext()
        let curl = Exercise(name: "Bicep Curl (Dumbbell)", muscleGroup: "Biceps")
        context.insert(curl)
        logPast(curl, sets: [SetValue(weightKg: 12, reps: 10)], in: context)
        let model = start(in: context)

        model.add(curl)
        XCTAssertEqual(model.workout.orderedExercises.first?.orderedSets.map(\.value), [SetValue(weightKg: 12, reps: 10)])
        XCTAssertNil(curl.tracking)
    }
}
