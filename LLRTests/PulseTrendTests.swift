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

    func testNightsWithoutTheWatchStayEmpty() {
        var archive = PulseArchive()
        archive.nights[today] = PulseNight(day: today, start: .distantPast, minutes: 420, deep: 80, light: 240, rem: 100)
        let nights = PulseTrend.sleep(archive, today: today, range: .week)
        XCTAssertEqual(nights.count, 7)
        XCTAssertEqual(nights.filter { $0.minutes != nil }.map(\.day), [today])
    }

    func testScrubbingPicksTheNearestMark() {
        let points = [PulseTrendPoint(day: 100), PulseTrendPoint(day: 107)]
        XCTAssertEqual(points.nearest(to: PulseDate.date(102))?.day, 100)
        XCTAssertEqual(points.nearest(to: PulseDate.date(105))?.day, 107)
        XCTAssertNil(points.nearest(to: nil))
    }

    private func demo() -> (PulseArchive, PulseMetrics) {
        let archive = PulseDemo.archive(today: today)
        return (archive, .compute(archive, today: today))
    }
}
