import XCTest
@testable import LLR

final class PulseSummaryTests: XCTestCase {
    private let today = day("2026-12-21")

    func testSteadyWeeksAreGoodToTrain() {
        let summary = summarise(steady())
        XCTAssertEqual(summary.title, "Good to train")
        XCTAssertEqual(summary.signals.map(\.kind), [.hrv, .restingHr, .sleep, .load])
        XCTAssertEqual(signal(.restingHr, summary).value, "50 bpm")
        XCTAssertEqual(signal(.sleep, summary).value, "7 h 30 min")
        XCTAssertEqual(signal(.sleep, summary).trend.count, 14)
    }

    func testLowHrvAloneIsOneThing() {
        var archive = steady()
        for d in today - 6...today { archive.hrv[d]?.lastNight = 40 }
        let summary = summarise(archive)
        XCTAssertEqual(signal(.hrv, summary).state, .watch)
        XCTAssertEqual(summary.title, "One thing to watch")
        XCTAssertTrue(summary.detail.contains("HRV"))
    }

    func testTwoSignalsMeanEasier() {
        var archive = steady()
        for d in today - 6...today {
            archive.hrv[d]?.lastNight = 40
            archive.days[d]?.restingHr = 56
        }
        XCTAssertEqual(summarise(archive).title, "Take it easier today")
    }

    func testRestingHrNeedsAFullFiveBeats() {
        var archive = steady()
        for d in today - 6...today { archive.days[d]?.restingHr = 54 }
        XCTAssertEqual(signal(.restingHr, summarise(archive)).state, .good)
        for d in today - 6...today { archive.days[d]?.restingHr = 55 }
        XCTAssertEqual(signal(.restingHr, summarise(archive)).state, .watch)
    }

    func testThreeShortNightsCountTwoDoNot() {
        var archive = steady()
        for d in [today, today - 2] { archive.nights[d]?.minutes = 419 }
        XCTAssertEqual(signal(.sleep, summarise(archive)).state, .good)
        archive.nights[today - 4]?.minutes = 419
        let sleep = signal(.sleep, summarise(archive))
        XCTAssertEqual(sleep.state, .watch)
        XCTAssertEqual(sleep.detail, "3 of 7 nights under 7 h")
    }

    func testASpikeInTraining() {
        var archive = steady()
        for d in today - 3...today { archive.activities["x\(d)"] = session("x\(d)", day: d, seconds: 9000) }
        XCTAssertEqual(signal(.load, summarise(archive)).state, .watch)
    }

    func testTheFirstWeekSaysItIsLearning() {
        let summary = summarise(steady(days: 6))
        XCTAssertEqual(summary.title, "Learning your normal")
        XCTAssertEqual(signal(.hrv, summary).detail, "6 of 21 nights")
        XCTAssertEqual(signal(.load, summary).detail, "7 of 28 days")
    }

    func testNoVerdictUnder21Nights() {
        for (nights, title) in [(7, "Learning your normal"), (20, "Learning your normal"), (21, "One thing to watch")] {
            var archive = steady(days: nights - 1)
            for d in today - 2...today { archive.nights[d]?.minutes = 380 }
            let summary = summarise(archive)
            XCTAssertEqual(summary.title, title, "\(nights) nights")
            XCTAssertEqual(signal(.sleep, summary).state, .watch)
        }
    }

    func testRowsWithoutAMeasurementAreNotRecentData() {
        var archive = steady()
        for d in today - 4...today {
            archive.days[d]?.restingHr = nil
            archive.hrv[d]?.lastNight = nil
            archive.nights[d]?.minutes = nil
        }
        XCTAssertEqual(summarise(archive).title, "No recent data")
    }

    func testOldDataIsNotPassedOffAsToday() {
        let archive = steady()
        let summary = PulseSummary(archive: archive, metrics: .compute(archive, today: today + 9), today: today + 9)
        XCTAssertEqual(summary.title, "No recent data")
    }

    func testAnEmptyArchiveIsLearning() {
        let summary = summarise(PulseArchive())
        XCTAssertEqual(summary.state, .learning)
        XCTAssertTrue(summary.signals.allSatisfy { $0.value == nil && $0.state == .learning })
    }

    func testDurationRoundsBeforeSplitting() {
        XCTAssertEqual(PulseSummary.duration(419.7), "7 h 0 min")
    }

    private func summarise(_ archive: PulseArchive) -> PulseSummary {
        PulseSummary(archive: archive, metrics: .compute(archive, today: today), today: today)
    }

    private func signal(_ kind: PulseSummary.Kind, _ summary: PulseSummary) -> PulseSummary.Signal {
        summary.signals.first { $0.kind == kind }!
    }

    private func steady(days: Int = 90) -> PulseArchive {
        var archive = PulseArchive()
        for d in today - days...today {
            archive.days[d] = PulseDay(day: d, restingHr: 50)
            archive.hrv[d] = PulseHrv(day: d, lastNight: d.isMultiple(of: 2) ? 58 : 62)
            archive.nights[d] = PulseNight(day: d, start: .distantPast, minutes: 450)
            if d.isMultiple(of: 2) { archive.activities["\(d)"] = session("\(d)", day: d, seconds: 3600) }
        }
        return archive
    }

    private func session(_ id: String, day: Int, seconds: Double) -> PulseActivity {
        PulseActivity(id: id, day: day, start: Date(timeIntervalSince1970: Double(day) * 86_400), seconds: seconds, averageHr: 140, maxHr: 185)
    }
}
