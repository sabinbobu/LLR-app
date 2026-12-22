import XCTest
@testable import LLR

final class PulseTrendTests: XCTestCase {
    private let today = day("2026-12-21") // a Monday

    func testEachRangeEndsTodayWithOneMarkPerDay() {
        let (archive, metrics) = demo()
        for range in [PulseRange.week, .month, .quarter] {
            let points = PulseTrend.points(.hrv, archive: archive, metrics: metrics, today: today, range: range)
            XCTAssertEqual(points.count, range.days)
            XCTAssertEqual(points.last?.day, today)
        }
    }

    func testAYearIsWholeWeeks() {
        let (archive, metrics) = demo()
        let points = PulseTrend.points(.load, archive: archive, metrics: metrics, today: today, range: .year)
        XCTAssertTrue((52...54).contains(points.count))
        XCTAssertTrue(points.allSatisfy { PulseDate.weekday($0.day) == 0 })
        let monday = today - 7
        let total = (monday...monday + 6).compactMap { metrics[$0]?.load.load }.reduce(0, +)
        XCTAssertEqual(points.first { $0.day == monday }?.value ?? 0, total, accuracy: 1e-9)
        let hrv = PulseTrend.points(.hrv, archive: archive, metrics: metrics, today: today, range: .year)
        let mean = PulseStats.mean((monday...monday + 6).compactMap { archive.hrv[$0]?.lastNight })
        XCTAssertEqual(hrv.first { $0.day == monday }?.value ?? 0, mean ?? -1, accuracy: 1e-9)
    }

    func testAGapInTheAverageStartsANewLine() {
        var archive = PulseArchive()
        for d in today - 29...today where !(today - 18...today - 10).contains(d) { archive.days[d] = PulseDay(day: d, restingHr: 50) }
        let points = PulseTrend.points(.restingHr, archive: archive, metrics: .compute(archive, today: today), today: today, range: .month)
        let before = points.last { $0.day < today - 18 && $0.average != nil }, after = points.last
        XCTAssertNotEqual(before?.run, after?.run)
        XCTAssertNil(points.first { $0.day == today - 12 }?.value)
    }

    func testTheBandBreaksAtItsOwnGaps() {
        // Seven weeks without the watch: the average stops within days, the 60-night band weeks later.
        var archive = PulseArchive()
        for d in today - 150...today where !(today - 79...today - 31).contains(d) { archive.hrv[d] = PulseHrv(day: d, lastNight: 60) }
        let points = quarter(.hrv, archive)
        let start = points[today - 89]!, noAverage = points[today - 40]!, noBand = points[today - 20]!, end = points[today]!
        XCTAssertEqual([start, noAverage, noBand, end].map { $0.average != nil }, [true, false, true, true])
        XCTAssertEqual([start, noAverage, noBand, end].map { $0.low != nil }, [true, true, false, true])
        XCTAssertEqual(start.bandRun, noAverage.bandRun, "only the average is missing")
        XCTAssertNotEqual(noAverage.bandRun, end.bandRun)
        XCTAssertEqual(noBand.run, end.run, "only the band is missing")
    }

    func testTheUsualLineBreaksAtItsOwnGaps() {
        // Two weeks without the watch: the usual looks a week further back, so it stops later.
        var archive = PulseArchive()
        for d in today - 150...today where !(today - 60...today - 47).contains(d) { archive.days[d] = PulseDay(day: d, restingHr: 50) }
        let points = quarter(.restingHr, archive)
        let start = points[today - 89]!, noAverage = points[today - 50]!, noUsual = points[today - 30]!, end = points[today]!
        XCTAssertEqual([start, noAverage, noUsual, end].map { $0.average != nil }, [true, false, true, true])
        XCTAssertEqual([start, noAverage, noUsual, end].map { $0.usual != nil }, [true, true, false, true])
        XCTAssertEqual(start.usualRun, noAverage.usualRun, "only the average is missing")
        XCTAssertNotEqual(noAverage.usualRun, end.usualRun)
        XCTAssertEqual(noUsual.run, end.run, "only the usual is missing")
    }

    func testTheCurrentWeekSaysItIsNotOver() {
        for now in today...today + 6 {
            XCTAssertEqual(PulseTrend.when(today, range: .year, today: now), "This week so far")
        }
        XCTAssertTrue(PulseTrend.when(today - 7, range: .year, today: today).hasPrefix("Week of "))
        XCTAssertTrue(PulseTrend.when(today, range: .year, today: today + 7).hasPrefix("Week of "))
        XCTAssertFalse(PulseTrend.when(today, range: .month, today: today).lowercased().contains("week"))
    }

    func testHeartRateBreaksWhereTheWatchWasOff() {
        // Exactly five minutes is still one line; a second more is a gap.
        let seconds: [Double] = [0, 120, 420, 721, 841, 2000]
        let samples = seconds.map { PulseHeartSample(time: Date(timeIntervalSince1970: 1_800_000_000 + $0), bpm: 120) }
        XCTAssertEqual(PulseHeartSample.runs(samples), [0, 0, 0, 1, 1, 2])
        XCTAssertEqual(PulseHeartSample.runs([]), [])
    }

    func testNightsWithoutTheWatchStayEmpty() {
        var archive = PulseArchive()
        archive.nights[today] = PulseNight(day: today, start: .distantPast, minutes: 420, deep: 80, light: 240, rem: 100)
        let nights = PulseTrend.sleep(archive, today: today, range: .week)
        XCTAssertEqual(nights.count, 7)
        XCTAssertEqual(nights.filter { $0.minutes != nil }.map(\.day), [today])
    }

    func testVo2MaxIsTheLastEstimateOfEachWeekForAYear() {
        var archive = PulseArchive()
        XCTAssertTrue(PulseTrend.vo2(archive, today: today).isEmpty)
        let lastWeek = today - 7
        archive.vo2 = [(today - 364, 40), (today - 363, 41), (lastWeek, 47.9), (lastWeek + 5, 48.2), (lastWeek + 5, 48.4)]
            .map { PulseVo2(day: $0.0, sport: "running", value: $0.1) }
        let points = PulseTrend.vo2(archive, today: today)
        XCTAssertEqual(points.map(\.day), [today - 363, lastWeek + 5], "no marks for the weeks between")
        XCTAssertEqual(points.map(\.value), [41, 48.4])
        XCTAssertEqual(points.last, archive.vo2.last, "the tab and the chart must show the same figure")
        XCTAssertTrue(PulseTrend.vo2(archive, today: today + 400).isEmpty, "too old to call current")
        XCTAssertGreaterThan(PulseTrend.vo2(demo().0, today: today).count, 40)
    }

    func testScrubbingPicksTheNearestMark() {
        let points = [PulseTrendPoint(day: 100), PulseTrendPoint(day: 107)]
        XCTAssertEqual(points.nearest(to: PulseDate.date(102))?.day, 100)
        XCTAssertEqual(points.nearest(to: PulseDate.date(105))?.day, 107)
        XCTAssertNil(points.nearest(to: nil))
    }

    private func quarter(_ kind: PulseSummary.Kind, _ archive: PulseArchive) -> [Int: PulseTrendPoint] {
        let points = PulseTrend.points(kind, archive: archive, metrics: .compute(archive, today: today), today: today, range: .quarter)
        return Dictionary(uniqueKeysWithValues: points.map { ($0.day, $0) })
    }

    private func demo() -> (PulseArchive, PulseMetrics) {
        let archive = PulseDemo.archive(today: today)
        return (archive, .compute(archive, today: today))
    }
}
