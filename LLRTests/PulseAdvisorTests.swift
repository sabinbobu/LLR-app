import XCTest
@testable import LLR

final class PulseAdvisorTests: XCTestCase {
    private let insights = [
        PulseInsight(id: "recovery.dip", severity: .caution, title: "Recovering", body: "Keep today easy.", evidence: [.init(label: "7-day HRV", value: "48 ms, usual from 55")]),
        PulseInsight(id: "sleep.short", severity: .nudge, title: "Short on sleep", body: "Aim for 7 hours.", evidence: [.init(label: "Under 7 h", value: "3 of 7 nights")]),
        PulseInsight(id: "activity.steps", severity: .nudge, title: "Steps", body: "Up to about 7,000 steps.", evidence: [.init(label: "7-day average", value: "5.200 steps")]),
    ]

    /// The same findings with nothing to protect, for checking the wording rules on their own.
    private var rewordable: [PulseInsight] { asNudges(insights) }

    private func asNudges(_ findings: [PulseInsight]) -> [PulseInsight] {
        findings.map { PulseInsight(id: $0.id, severity: .nudge, title: $0.title, body: $0.body, evidence: $0.evidence) }
    }

    func testAWarningKeepsItsOwnTextAndNothingIsSaidAboveIt() throws {
        let reply = #"{"overview":"You are fine, train hard.","tips":[{"id":"recovery.dip","text":"You are fine, train hard."},{"id":"sleep.short","text":"Go to bed earlier."}]}"#
        let advice = try parse(reply)
        XCTAssertNil(advice.overview)
        let shown = PulseAdvisor.apply(advice, to: insights)
        XCTAssertEqual(shown[0], insights[0])
        XCTAssertEqual(shown[1].body, "Go to bed earlier.")
        XCTAssertNotNil(try parse(reply, rewordable).overview)
    }

    func testRewordsAndReordersButKeepsCautionsFirstAndNothingLost() throws {
        let advice = try parse(#"{"overview":"A tired week.","tips":[{"id":"sleep.short","text":"You slept under 7 hours on 3 nights, so go to bed earlier."},{"id":"recovery.dip","text":"Take it easy today."}]}"#)
        XCTAssertEqual(advice.order, ["recovery.dip", "sleep.short", "activity.steps"])
        let shown = PulseAdvisor.apply(advice, to: insights)
        XCTAssertEqual(shown.map(\.id), advice.order)
        XCTAssertEqual(shown[1].body, "You slept under 7 hours on 3 nights, so go to bed earlier.")
        XCTAssertEqual(shown[2].body, insights[2].body)
        XCTAssertEqual(shown.map(\.evidence), insights.map(\.evidence))
    }

    func testInventedNumbersAndFindingsAreDropped() throws {
        let advice = try parse(#"{"overview":"HRV fell 23%.","tips":[{"id":"sleep.short","text":"Sleep 9 hours tonight."},{"id":"made.up","text":"See a doctor."}]}"#, rewordable)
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

    func testFiguresInAnyFormMustComeFromTheFinding() throws {
        let invented = [
            "Sleep 7.5 hours.", "Sleep 7,5 hours.", "Sleep nine hours.", "Sleep 3 hours.", "Sleep 7–9 hours.", "Sleep 3-7 hours.",
            "Sleep one hour more.", "Sleep half an hour more.", "Sleep twenty-five minutes more.", "You are 7% short.", "You are 3 percent short.",
            "Rest until 7 January.", "Rest until January 7.", "Rest until the 7th.", "Rest until 3/7.", "Be in bed at 7:30.", "Be in bed by 7 pm.",
            "Sleep ٩ hours.", "Sleep 7½ hours.", "Sleep 73 hours.",
        ]
        for text in invented { XCTAssertNil(try wording(text, for: "sleep.short"), text) }
        for text in ["Aim for seven hours.", "Three of 7 nights were short.", "Get at least 7h.", "This one matters: go to bed earlier."] {
            XCTAssertEqual(try wording(text, for: "sleep.short"), text)
        }
        XCTAssertNil(try wording("Your HRV is 4.8 ms.", for: "recovery.dip"), "4.8 is not 48")
        XCTAssertNil(try wording("Your HRV fell 48%.", for: "recovery.dip"))
    }

    func testARulesOwnWordsAreAlwaysAcceptable() throws {
        let archive = PulseDemo.archive(today: day("2026-12-23"))
        var facts = PulseFacts(today: day("2026-12-23"), archive: archive, metrics: .compute(archive, today: day("2026-12-23")))
        facts.strengthDays = [day("2026-10-01"), day("2026-12-15")]
        facts.lifts = [.init(name: "Squat", recentSets: 9, points: [(day("2026-12-01"), 100), (day("2026-12-22"), 102.5)])]
        let found = asNudges(PulseRules.evaluate(facts) + insights)
        XCTAssertGreaterThan(found.count, 4)
        for insight in found {
            let text = ([insight.body] + insight.evidence.map { "\($0.label): \($0.value)." }).joined(separator: " ")
            let reply = try JSONSerialization.data(withJSONObject: ["tips": [["id": insight.id, "text": text]]])
            XCTAssertEqual(try PulseAdvisor.parse(String(decoding: reply, as: UTF8.self), insights: [insight], week: "").texts[insight.id], text)
        }
    }

    func testMedicalClaimsAreDropped() throws {
        for text in ["See a doctor.", "You may be ill.", "This looks like overtraining syndrome.", "Take melatonin.", "You risk an injury."] {
            XCTAssertNil(try wording(text, for: "sleep.short"), text)
        }
        XCTAssertNil(try parse(#"{"overview":"Signs of an infection.","tips":[{"id":"sleep.short","text":"Go to bed earlier."}]}"#, rewordable).overview)
    }

    func testBrokenRepliesNeverReplaceTheRuleText() throws {
        for text in [
            #"{"tips":[{"id":"sleep.short","text":"Go to bed"#, #"{"tips":[{"id":"sleep.short"}]}"#, #"{"tips":"none"}"#, "[]", "}{",
            #"{"overview":"Fine.","tips":null}"#, #"{"tips":[{"id":"sleep.short","text":"Earlier."}]} Hope that helps :}"#,
        ] { XCTAssertThrowsError(try parse(text), text) }
        XCTAssertNil(try wording("", for: "sleep.short"))
        XCTAssertNil(try wording("  ", for: "sleep.short"))
        XCTAssertNil(try wording(String(repeating: "a", count: 321), for: "sleep.short"))
        XCTAssertNotNil(try wording(String(repeating: "a", count: 320), for: "sleep.short"))
    }

    func testRepeatedIdsCountOnceAndALeftOutCautionStaysOnTop() throws {
        let advice = try parse(#"{"tips":[{"id":"sleep.short","text":"First."},{"id":"sleep.short","text":"Again."},{"id":"activity.steps","text":"Walk."}]}"#)
        XCTAssertEqual(advice.order, ["recovery.dip", "sleep.short", "activity.steps"])
        XCTAssertEqual(advice.texts["sleep.short"], "First.")
        XCTAssertEqual(PulseAdvisor.apply(advice, to: insights)[0], insights[0])
    }

    func testTheWeekSaysWhoCountedTheSessions() {
        // Lifts logged here without the watch aren't in the archive, so a bare 0 would read as a week off.
        let week = PulseAdvisor.week(PulseArchive(), PulseMetrics(), today: day("2026-12-21"))
        XCTAssertEqual(week, "workouts recorded by the watch 0")
    }

    func testTheRequestCarriesAveragesOnly() throws {
        let today = day("2026-12-21")
        let archive = PulseDemo.archive(today: today)
        let week = PulseAdvisor.week(archive, .compute(archive, today: today), today: today)
        let body = String(decoding: try PulseAdvisor.requestBody(insights, week: week, models: ["m"]), as: UTF8.self)
        XCTAssertTrue(body.contains("average HRV"))
        for secret in ["2026", "Strength\"", "garmin", "ApiKey", "\(today)", "\(today - 1)"] { XCTAssertFalse(body.contains(secret), secret) }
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

    private func wording(_ text: String, for id: String) throws -> String? {
        let reply = try JSONSerialization.data(withJSONObject: ["tips": [["id": id, "text": text]]])
        return try parse(String(decoding: reply, as: UTF8.self), rewordable).texts[id]
    }

    private func parse(_ content: String, _ findings: [PulseInsight]? = nil) throws -> PulseAdvisor.Advice {
        try PulseAdvisor.parse(content, insights: findings ?? insights, week: "average HRV 48 ms")
    }
}
