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
