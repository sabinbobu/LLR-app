import SwiftData
import XCTest
@testable import LLR

final class PulseRulesTests: XCTestCase {
    private let today = day("2026-12-23") // Wednesday: last full week is 14–20 December

    func testNoDataMeansNoAdvice() {
        XCTAssertTrue(PulseRules.evaluate(facts(PulseArchive())).isEmpty)
    }

    func testRecoveryDipNeedsBothSignals() {
        var archive = steady()
        for d in today - 6...today { archive.hrv[d]?.lastNight = 40 }
        XCTAssertNil(PulseRules.recoveryDip(facts(archive)))
        for d in today - 6...today { archive.days[d]?.restingHr = 57 }
        XCTAssertEqual(PulseRules.recoveryDip(facts(archive))?.severity, .caution)
        XCTAssertEqual(PulseRules.evaluate(facts(archive)).first?.id, "recovery.dip")
    }

    func testSleepRules() {
        var archive = steady()
        XCTAssertNil(PulseRules.sleepShort(facts(archive)))
        XCTAssertNil(PulseRules.sleepIrregular(facts(archive)))
        for d in today - 2...today { archive.nights[d]?.minutes = 380 }
        XCTAssertEqual(PulseRules.sleepShort(facts(archive))?.evidence.first?.value, "3 of 7 nights")
        for d in today - 13...today { archive.nights[d]?.bedtime = d.isMultiple(of: 2) ? -90 : 90 }
        XCTAssertNotNil(PulseRules.sleepIrregular(facts(archive)))
    }

    func testASteadierBedtimeIsAWin() {
        var archive = steady()
        XCTAssertNil(PulseRules.steadierBedtime(facts(archive)))
        for d in today - 27...today - 14 { archive.nights[d]?.bedtime = d.isMultiple(of: 2) ? -40 : 40 }
        XCTAssertNotNil(PulseRules.steadierBedtime(facts(archive)))
    }

    func testIntensityCountsVigorousTwiceAndOnlyLastWeek() {
        var archive = steady()
        for d in today - 30...today { archive.days[d]?.moderateMinutes = 0; archive.days[d]?.vigorousMinutes = 0 }
        for d in day("2026-12-14")...day("2026-12-20") { archive.days[d]?.vigorousMinutes = 10 }
        XCTAssertEqual(PulseRules.intensityMinutes(facts(archive))?.evidence.first?.value, "140 of 150 min")
        archive.days[day("2026-12-14")]?.moderateMinutes = 10
        XCTAssertNil(PulseRules.intensityMinutes(facts(archive)))
    }

    func testStepsBelowSevenThousand() {
        var archive = steady()
        XCTAssertNil(PulseRules.steps(facts(archive)))
        for d in today - 6...today { archive.days[d]?.steps = 6999 }
        XCTAssertNotNil(PulseRules.steps(facts(archive)))
    }

    func testALateHardSessionBeforeAShortNight() {
        var archive = steady()
        archive.nights[today]?.minutes = 400
        let bed = archive.nights[today]!.start
        archive.activities["late"] = PulseActivity(id: "late", day: today - 1, start: bed.addingTimeInterval(-5400), seconds: 3600, averageHr: 160, maxHr: 190)
        XCTAssertNotNil(PulseRules.lateSession(facts(archive)))
        archive.activities["late"]?.averageHr = 120
        XCTAssertNil(PulseRules.lateSession(facts(archive)))
    }

    func testStrengthFrequencyAndStreak() {
        var f = facts(steady())
        f.strengthDays = [today - 40, day("2026-12-15")]
        XCTAssertEqual(PulseRules.strengthFrequency(f)?.evidence.first?.value, "1 session")
        f.strengthDays = [day("2026-12-15")]
        XCTAssertNil(PulseRules.strengthFrequency(f), "a first week is not a lapse")
        f.strengthDays = (1...4).flatMap { [day("2026-12-21") - 7 * $0, day("2026-12-21") - 7 * $0 + 2] }
        XCTAssertEqual(PulseRules.streak(f)?.evidence.first?.value, "4 weeks")
    }

    func testVolumeNamesTheMuscleFurthestBehind() {
        var f = facts(steady())
        f.strengthDays = [today - 40]
        func sets(_ muscle: MuscleGroup, _ count: Int, on text: String) -> [MuscleRecovery.Entry] {
            (0..<count).map { _ in .init(exerciseName: "x", muscle: muscle.rawValue, secondaryMuscles: [], completedAt: PulseDate.date(day(text)).addingTimeInterval(43_200)) }
        }
        f.sets = sets(.chest, 12, on: "2026-12-08") + sets(.biceps, 6, on: "2026-12-08") + sets(.calves, 6, on: "2026-12-08")
            + sets(.chest, 12, on: "2026-12-20") + sets(.biceps, 4, on: "2026-12-14") + sets(.calves, 8, on: "2026-12-14")
        let insight = PulseRules.strengthVolume(f)
        XCTAssertEqual(insight?.evidence.map(\.label), ["Biceps", "Calves"])
        XCTAssertEqual(insight?.evidence.first?.value, "4 of 10 sets")
    }

    func testPlateauAndRecord() {
        var f = facts(steady())
        let weekly = (0..<10).map { (day: today - 63 + 7 * $0, kg: 100.0) }
        f.lifts = [.init(name: "Squat", recentSets: 30, points: weekly)]
        XCTAssertEqual(PulseRules.plateau(f)?.evidence.first?.value, "9 weeks")
        XCTAssertNil(PulseRules.record(f))
        f.lifts = [.init(name: "Squat", recentSets: 30, points: weekly.dropLast() + [(day: today, kg: 104.5)])]
        XCTAssertNil(PulseRules.plateau(f))
        XCTAssertEqual(PulseRules.record(f)?.evidence.map(\.value), ["\(WeightUnit.kg.format(kg: 104.5)) kg", "\(WeightUnit.kg.format(kg: 100)) kg"])
    }

    func testSleepAndCardioRulesWaitForThreeWeeks() {
        var archive = steady()
        for d in today - 13...today {
            archive.nights[d]?.minutes = 380
            archive.nights[d]?.bedtime = d.isMultiple(of: 2) ? -90 : 90
        }
        for d in today - 90...today { archive.days[d]?.moderateMinutes = 5; archive.days[d]?.vigorousMinutes = 0 }
        func keeping(_ count: Int) -> PulseFacts {
            var short = archive
            short.nights = archive.nights.filter { $0.key > today - count }
            short.days = archive.days.filter { $0.key > today - count }
            return facts(short)
        }
        for rule in [PulseRules.sleepShort, PulseRules.sleepIrregular, PulseRules.intensityMinutes] {
            XCTAssertNil(rule(keeping(20)))
            XCTAssertNotNil(rule(keeping(21)))
        }
    }

    func testThresholdsAreExact() {
        var archive = steady()
        for d in today - 2...today { archive.nights[d]?.minutes = 420 }
        XCTAssertNil(PulseRules.sleepShort(facts(archive)), "7 h is enough")
        for d in today - 2...today { archive.nights[d]?.minutes = 419 }
        XCTAssertNotNil(PulseRules.sleepShort(facts(archive)))

        for d in today - 6...today { archive.hrv[d]?.lastNight = 40; archive.days[d]?.restingHr = 55 }
        XCTAssertNotNil(PulseRules.recoveryDip(facts(archive)), "a rise of exactly 5")
        archive.days[today]?.restingHr = 54
        XCTAssertNil(PulseRules.recoveryDip(facts(archive)))

        for d in today - 6...today { archive.days[d]?.steps = 7000 }
        XCTAssertNil(PulseRules.steps(facts(archive)))

        func ratio(_ value: Double) -> PulseFacts {
            let load = PulseLoad.Day(day: today, load: 0, acute: 0, chronic: 0, form: 0, ratio: value)
            return PulseFacts(today: today, archive: PulseArchive(), metrics: PulseMetrics(days: [.init(day: today, load: load, hrv: .init())]))
        }
        XCTAssertNil(PulseRules.loadSpike(ratio(1.3)))
        XCTAssertNotNil(PulseRules.loadSpike(ratio(1.31)))
    }

    func testHabitAndLateSessionLimitsAreExact() {
        var f = facts(steady())
        f.strengthDays = [today - 20]
        XCTAssertNil(PulseRules.strengthFrequency(f))
        f.strengthDays = [today - 21]
        XCTAssertNotNil(PulseRules.strengthFrequency(f))

        for (age, stalled) in [(41, false), (42, true)] {
            f.lifts = [.init(name: "Squat", recentSets: 30, points: (0...9).map { (day: today - 63 + 7 * $0 - ($0 == 3 ? age - 42 : 0), kg: $0 == 3 ? 110 : 100) })]
            XCTAssertEqual(PulseRules.plateau(f) != nil, stalled, "\(age) days")
        }

        var archive = steady()
        archive.nights[today]?.minutes = 400
        let bed = archive.nights[today]!.start
        for (gap, average, late) in [(3600.0, 154, true), (3601, 154, false), (0, 154, true), (-1, 154, false), (3600, 153, false)] {
            archive.activities["x"] = PulseActivity(id: "x", day: today - 1, start: bed.addingTimeInterval(-gap - 1800), seconds: 1800, averageHr: average, maxHr: 200)
            XCTAssertEqual(PulseRules.lateSession(facts(archive)) != nil, late, "\(gap) s, \(average) bpm")
        }
    }

    func testLastWeekRunsMondayToSunday() {
        for (now, monday) in [("2026-12-20", "2026-12-07"), ("2026-12-21", "2026-12-14"), ("2027-01-03", "2026-12-21")] {
            let week = PulseFacts(today: day(now), archive: PulseArchive(), metrics: PulseMetrics()).lastWeek
            XCTAssertEqual(week, day(monday)...day(monday) + 6, now)
        }
    }

    func testARecordingWithoutALengthIsNotALateSession() {
        var archive = steady()
        archive.nights[today]?.minutes = 400
        archive.activities["x"] = PulseActivity(id: "x", day: today - 1, start: archive.nights[today]!.start.addingTimeInterval(-1800), averageHr: 160, maxHr: 190)
        XCTAssertNil(PulseRules.lateSession(facts(archive)))
    }

    @MainActor
    func testOnlyLoadedLiftsCompeteToBeMainLifts() throws {
        let container = try ModelContainer(for: Workout.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        func log(_ name: String, kg: Double, sets: Int, daysAgo: Int) -> Workout {
            let start = PulseDate.date(today - daysAgo).addingTimeInterval(64_800)
            let workout = Workout(startedAt: start), entry = WorkoutExercise(order: 0)
            container.mainContext.insert(workout)
            container.mainContext.insert(entry)
            workout.endedAt = start.addingTimeInterval(3600)
            let exercise = exercises[name] ?? Exercise(name: name, muscleGroup: MuscleGroup.chest.rawValue, isCustom: true)
            exercises[name] = exercise
            entry.exercise = exercise
            entry.workout = workout
            workout.exercises.append(entry)
            for order in 0..<sets {
                let set = SetEntry(order: order, weightKg: kg, reps: 5)
                set.completedAt = start
                container.mainContext.insert(set)
                entry.sets.append(set)
            }
            return workout
        }
        var exercises: [String: Exercise] = [:]
        let workouts = [
            log("Push Up", kg: 0, sets: 9, daysAgo: 3), log("Sit Up", kg: 0, sets: 9, daysAgo: 3), log("Dip", kg: 0, sets: 9, daysAgo: 3),
            log("Pull Up (Assisted)", kg: 20, sets: 9, daysAgo: 10), log("Pull Up (Assisted)", kg: 30, sets: 9, daysAgo: 2),
            log("Squat", kg: 100, sets: 3, daysAgo: 10), log("Squat", kg: 105, sets: 3, daysAgo: 2),
        ]
        let facts = PulseFacts(archive: PulseArchive(), metrics: PulseMetrics(), today: today, workouts: workouts)
        XCTAssertEqual(PulseRules.record(facts)?.title, "New best on Squat")
    }

    @MainActor
    func testEveryRecordingOfALoggedSessionIsThatSession() throws {
        let container = try ModelContainer(for: Workout.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let start = PulseDate.date(today - 1).addingTimeInterval(64_800)
        func log(_ from: Date, _ section: WorkoutSection) -> Workout {
            let workout = Workout(startedAt: from)
            workout.endedAt = from.addingTimeInterval(3600)
            workout.section = section
            container.mainContext.insert(workout)
            return workout
        }
        let workouts = [log(start, .gym), log(start.addingTimeInterval(-86_400), .kineto)]
        var archive = PulseArchive()
        // The watch was stopped and restarted halfway through the lift.
        for (id, offset, seconds) in [("a", 0.0, 1500.0), ("b", 1800, 1700), ("back care", -86_400, 3600)] {
            archive.activities[id] = PulseActivity(id: id, day: today - 1, start: start.addingTimeInterval(offset), type: "strength_training", seconds: seconds)
        }
        XCTAssertEqual(PulseFacts(archive: archive, metrics: PulseMetrics(), today: today, workouts: workouts).strengthDays, [today - 1])
    }

    @MainActor
    func testASessionInBothAppsCountsOnce() throws {
        let container = try ModelContainer(for: Workout.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let start = PulseDate.date(today - 1).addingTimeInterval(64_800)
        let workout = Workout(startedAt: start)
        workout.endedAt = start.addingTimeInterval(3600)
        container.mainContext.insert(workout)
        var archive = PulseArchive()
        archive.activities["same"] = PulseActivity(id: "same", day: today - 1, start: start, type: "strength_training", seconds: 3500)
        archive.activities["other"] = PulseActivity(id: "other", day: today - 3, start: start.addingTimeInterval(-172_800), type: "strength_training", seconds: 3500)
        let facts = PulseFacts(archive: archive, metrics: PulseMetrics(), today: today, workouts: [workout])
        XCTAssertEqual(facts.strengthDays.sorted(), [today - 3, today - 1])
    }

    @MainActor
    func testOnlyARealChangeAsksForNewFindings() throws {
        let container = try ModelContainer(for: Workout.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let workouts = (1...3).map { weeksAgo in
            let workout = Workout(startedAt: PulseDate.date(today - 7 * weeksAgo))
            workout.endedAt = workout.startedAt.addingTimeInterval(3600)
            container.mainContext.insert(workout)
            return workout
        }
        func fingerprint(_ archive: PulseArchive, isSyncing: Bool = false, _ workouts: [Workout]) -> [AnyHashable] {
            PulseFacts.fingerprint(archive: archive, today: today, isSyncing: isSyncing, workouts: workouts, unit: .kg)
        }
        var archive = steady()
        let before = fingerprint(archive, workouts), during = fingerprint(archive, isSyncing: true, workouts)
        archive.nights[today] = nil
        XCTAssertEqual(fingerprint(archive, isSyncing: true, workouts), during, "a block saved by a running sync")
        XCTAssertNotEqual(fingerprint(archive, workouts), during, "a sync that ended early")
        archive.lastSync = .now
        XCTAssertNotEqual(fingerprint(archive, workouts), before, "a finished sync")

        XCTAssertNotEqual(fingerprint(steady(), Array(workouts.dropLast())), before, "a deleted workout")
        workouts[2].reschedule(startingAt: PulseDate.date(today - 30))
        XCTAssertNotEqual(fingerprint(steady(), workouts), before, "an old workout moved to another day")
    }

    private func facts(_ archive: PulseArchive) -> PulseFacts {
        PulseFacts(today: today, archive: archive, metrics: .compute(archive, today: today))
    }

    private func steady() -> PulseArchive {
        var archive = PulseArchive()
        for d in today - 90...today {
            let midnight = Date(timeIntervalSince1970: Double(d) * 86_400)
            archive.days[d] = PulseDay(day: d, steps: 9000, moderateMinutes: 30, vigorousMinutes: 5, restingHr: 50)
            archive.hrv[d] = PulseHrv(day: d, lastNight: d.isMultiple(of: 2) ? 58 : 62)
            archive.nights[d] = PulseNight(day: d, start: midnight, minutes: 450, bedtime: 0, wake: 470)
        }
        return archive
    }
}
