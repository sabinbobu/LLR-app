import XCTest
@testable import LLR

final class PulseAdvisorTests: XCTestCase {
    private let insights = [
        PulseInsight(id: "recovery.dip", severity: .caution, title: "Recovering", body: "Keep today easy.", evidence: [.init(label: "7-day HRV", value: "48 ms, usual from 55")]),
        PulseInsight(id: "sleep.short", severity: .nudge, title: "Short on sleep", body: "Aim for 7 hours.", evidence: [.init(label: "Under 7 h", value: "3 of 7 nights")]),
        PulseInsight(id: "activity.steps", severity: .nudge, title: "Steps", body: "Up to about 7,000 steps.", evidence: [.init(label: "7-day average", value: "5.200 steps")]),
    ]

    func testRewordsAndReordersButKeepsCautionsFirstAndNothingLost() throws {
        let advice = try parse(#"{"overview":"A tired week.","tips":[{"id":"sleep.short","text":"You slept under 7 hours on 3 nights, so go to bed earlier."},{"id":"recovery.dip","text":"Take it easy today."}]}"#)
        XCTAssertEqual(advice.order, ["recovery.dip", "sleep.short", "activity.steps"])
        let shown = PulseAdvisor.apply(advice, to: insights)
        XCTAssertEqual(shown.map(\.id), advice.order)
        XCTAssertEqual(shown[0].body, "Take it easy today.")
        XCTAssertEqual(shown[2].body, insights[2].body)
        XCTAssertEqual(shown.map(\.evidence), insights.map(\.evidence))
        XCTAssertEqual(advice.overview, "A tired week.")
    }

    func testInventedNumbersAndFindingsAreDropped() throws {
        let advice = try parse(#"{"overview":"HRV fell 23%.","tips":[{"id":"sleep.short","text":"Sleep 9 hours tonight."},{"id":"made.up","text":"See a doctor."}]}"#)
        XCTAssertNil(advice.texts["sleep.short"])
        XCTAssertNil(advice.overview)
        XCTAssertFalse(advice.order.contains("made.up"))
        XCTAssertEqual(PulseAdvisor.apply(advice, to: insights).count, 3)
    }

    func testThousandsSeparatorsAreTheSameNumber() throws {
        let advice = try parse(#"{"tips":[{"id":"activity.steps","text":"You average 5,200 steps; 7000 is a good aim."}]}"#)
        XCTAssertNotNil(advice.texts["activity.steps"])
    }

    func testFencedJsonIsReadAndRubbishThrows() throws {
        XCTAssertNoThrow(try parse("Sure!\n```json\n{\"tips\":[{\"id\":\"sleep.short\",\"text\":\"Go to bed earlier.\"}]}\n```"))
        for text in ["", "no", "{}", #"{"tips":[]}"#, #"{"tips":[{"id":"x","text":"y"}]}"#] { XCTAssertThrowsError(try parse(text), text) }
    }

    func testTheRequestCarriesAveragesOnly() throws {
        let today = day("2026-12-21")
        let archive = PulseDemo.archive(today: today)
        let week = PulseAdvisor.week(archive, .compute(archive, today: today), today: today)
        let body = String(decoding: try PulseAdvisor.requestBody(insights, week: week, models: ["m"]), as: UTF8.self)
        XCTAssertTrue(body.contains("average HRV"))
        for secret in ["2026", "Strength\"", "garmin", "ApiKey"] { XCTAssertFalse(body.contains(secret), secret) }
    }

    @MainActor
    func testAFailedRequestKeepsTheRulesAndSaysWhy() async {
        let model = PulseAdviceModel { _ in throw OpenRouterClient.ClientError.rateLimited }
        await model.request(insights, week: "", model: "m")
        XCTAssertNil(model.advice(for: insights))
        XCTAssertEqual(model.problem, PulseAdviceModel.message(OpenRouterClient.ClientError.rateLimited))
        XCTAssertFalse(model.isAsking)
    }

    @MainActor
    func testAdviceStopsApplyingWhenTheFindingsChange() async {
        let reply = #"{"choices":[{"message":{"content":"{\"tips\":[{\"id\":\"sleep.short\",\"text\":\"Go to bed earlier.\"}]}"}}]}"#
        let model = PulseAdviceModel { _ in Data(reply.utf8) }
        await model.request(insights, week: "", model: "m")
        XCTAssertNotNil(model.advice(for: insights))
        XCTAssertNil(model.advice(for: Array(insights.dropLast())))
    }

    private func parse(_ content: String) throws -> PulseAdvisor.Advice {
        try PulseAdvisor.parse(content, insights: insights, week: "average HRV 48 ms")
    }
}
