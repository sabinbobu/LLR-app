import XCTest
@testable import LLR

/// Expected values are Garmin-mcp's own test vectors, so both versions agree on the maths.
final class PulseMetricsTests: XCTestCase {
    func testTrimp() throws {
        XCTAssertEqual(try XCTUnwrap(PulseLoad.trimp(minutes: 60, average: 150, resting: 50, max: 190)), 108.095, accuracy: 0.005)
        XCTAssertNil(PulseLoad.trimp(minutes: 60, average: 150, resting: 190, max: 190))
        XCTAssertNil(PulseLoad.trimp(minutes: 0, average: 150, resting: 50, max: 190))
    }

    func testAcuteChronicAndLaggedForm() {
        let days = PulseLoad.series([0: 100], from: 0, through: 1)
        XCTAssertEqual(days[0].acute, 13.312, accuracy: 0.0005)
        XCTAssertEqual(days[0].chronic, 2.353, accuracy: 0.0005)
        XCTAssertEqual(days[0].form, 0)
        XCTAssertEqual(days[1].form, -10.959, accuracy: 0.0005)
        XCTAssertEqual(days[1].load, 0)
    }

    func testLoadRatioWaitsFor28DaysThenSettlesAtOne() throws {
        let loads = Dictionary(uniqueKeysWithValues: (0..<200).map { ($0, 50.0) })
        let days = PulseLoad.series(loads, from: 0, through: 199)
        XCTAssertNil(days[26].ratio)
        XCTAssertNotNil(days[27].ratio)
        XCTAssertEqual(try XCTUnwrap(days[199].ratio), 1, accuracy: 0.005)
    }

    func testHrvBandNeeds21PriorNightsAndTheWeekNeeds4() throws {
        let hrv = series(21) { $0.isMultiple(of: 2) ? 66 : 55 }
        XCTAssertNil(PulseBaselines.hrv(hrv, on: 20).low)
        let ready = PulseBaselines.hrv(hrv, on: 21)
        XCTAssertGreaterThan(try XCTUnwrap(ready.high), try XCTUnwrap(ready.low))
        XCTAssertNil(PulseBaselines.hrv(series(3) { _ in 60 }, on: 2).week)
        XCTAssertEqual(try XCTUnwrap(PulseBaselines.hrv(series(4) { _ in 60 }, on: 3).week), 60, accuracy: 1e-9)
    }

    func testMissingDaysAreSkippedNotZero() {
        var resting = series(30) { _ in 50 }
        resting[28] = nil
        XCTAssertEqual(PulseBaselines.restingHr(resting, on: 29).week, 50)
    }

    func testRestingHrComparesTheWeekWithTheMonthBefore() {
        let result = PulseBaselines.restingHr(series(40) { $0 >= 33 ? 60 : 50 }, on: 39)
        XCTAssertEqual(result.week, 60)
        XCTAssertEqual(result.baseline, 50)
    }

    func testClockTimesWrapAtMidnight() throws {
        XCTAssertEqual(try XCTUnwrap(PulseSleep.spread([-30, 30])), 30.04, accuracy: 0.05)
        XCTAssertEqual(try XCTUnwrap(PulseSleep.spread([1410, 30])), 30.04, accuracy: 0.05)
        XCTAssertEqual(try XCTUnwrap(PulseSleep.meanTime([1410, 30])), 0, accuracy: 1e-5)
        XCTAssertEqual(PulseSleep.spread([60, 60, 60]) ?? -1, 0, accuracy: 1e-4)
    }

    func testWeekendShift() throws {
        let nights = ["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-19", "2026-12-20"].enumerated().map { index, date in
            index < 3 ? (day: day(date), bedtime: -60.0, wake: 420.0) : (day: day(date), bedtime: 60.0, wake: 540.0)
        }
        XCTAssertEqual(try XCTUnwrap(PulseSleep.weekendShift(nights)), 120, accuracy: 1e-5)
        XCTAssertNil(PulseSleep.weekendShift(Array(nights.prefix(3))))
    }

    func testComputeCoversEveryDayAndSkipsSessionsWithoutHeartRate() throws {
        var archive = PulseArchive()
        for d in 100..<140 { archive.days[d] = PulseDay(day: d, steps: 8000, restingHr: 50) }
        archive.days[139] = nil // the watch was off last night
        archive.activities["a"] = activity("a", day: 139, average: 150, max: 190)
        archive.activities["b"] = activity("b", day: 120, average: nil, max: nil)
        let metrics = PulseMetrics.compute(archive, today: 141)
        XCTAssertEqual(metrics.days.count, 42)
        XCTAssertEqual(try XCTUnwrap(metrics.sessionLoads["a"]), 108.095, accuracy: 0.005)
        XCTAssertNil(metrics.sessionLoads["b"])
        XCTAssertEqual(metrics[139]?.load.load ?? 0, 108.095, accuracy: 0.005)
        XCTAssertEqual(metrics[141]?.stepsWeek, 8000)
        XCTAssertNil(metrics[142])
        XCTAssertNil(metrics[99])
    }

    func testAHeartRateOfZeroIsNoReading() {
        var archive = PulseArchive()
        for d in 100..<140 { archive.days[d] = PulseDay(day: d, restingHr: d == 139 ? 0 : 50) }
        archive.activities["a"] = activity("a", day: 139, average: 150, max: 190)
        archive.activities["b"] = activity("b", day: 120, average: 0, max: 190)
        let metrics = PulseMetrics.compute(archive, today: 139)
        XCTAssertEqual(metrics.sessionLoads, [:])
        XCTAssertEqual(metrics[139]?.load.load, 0)
    }

    func testAnEmptyArchiveHasNoMetrics() {
        XCTAssertEqual(PulseMetrics.compute(PulseArchive(), today: 100), PulseMetrics())
    }

    func testTwoYearsComputesQuickly() {
        var archive = PulseArchive()
        for d in 0..<760 {
            archive.days[d] = PulseDay(day: d, steps: 8000, restingHr: 50)
            archive.hrv[d] = PulseHrv(day: d, lastNight: 60)
            archive.activities["\(d)"] = activity("\(d)", day: d, average: 140, max: 180)
        }
        let start = Date.now
        _ = PulseMetrics.compute(archive, today: 760)
        // Debug build on a shared CI machine; the point is to catch something quadratic.
        XCTAssertLessThan(Date.now.timeIntervalSince(start), 3)
    }

    private func series(_ count: Int, _ value: (Int) -> Double) -> PulseSeries {
        Dictionary(uniqueKeysWithValues: (0..<count).map { ($0, value($0)) })
    }

    private func activity(_ id: String, day: Int, average: Int?, max: Int?) -> PulseActivity {
        PulseActivity(id: id, day: day, start: Date(timeIntervalSince1970: Double(day) * 86_400 + 60_000), seconds: 3600, averageHr: average, maxHr: max)
    }
}
