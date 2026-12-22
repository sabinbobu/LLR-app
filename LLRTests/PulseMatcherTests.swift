import XCTest
@testable import LLR

final class PulseMatcherTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testOffsetStartsStillMatch() {
        let lift = session(0, 60)
        XCTAssertEqual(PulseMatcher.match([lift], [activity("a", 5, 70)])[lift.id]?.id, "a")
    }

    func testTheThresholdIsHalfTheShorterOne() {
        let lift = session(0, 60)
        XCTAssertNotNil(PulseMatcher.match([lift], [activity("a", 40, 80)])[lift.id])
        XCTAssertNil(PulseMatcher.match([lift], [activity("a", 41, 81)])[lift.id])
        XCTAssertNil(PulseMatcher.match([lift], [activity("a", 60, 120)])[lift.id])
    }

    func testOneRecordingGoesToOneWorkout() {
        let first = session(0, 30), second = session(30, 90)
        let matched = PulseMatcher.match([first, second], [activity("a", 0, 90)])
        XCTAssertEqual(matched.count, 1)
        XCTAssertEqual(matched[second.id]?.id, "a")
    }

    func testARunIsNotALift() {
        let lift = session(0, 60), run = session(0, 60, isRun: true)
        let matched = PulseMatcher.match([lift, run], [activity("r", 0, 60, type: "treadmill_running")])
        XCTAssertEqual(matched[run.id]?.id, "r")
        XCTAssertNil(matched[lift.id])
    }

    func testRunsNamedWithoutRunningAreRuns() {
        let run = session(0, 60, isRun: true)
        XCTAssertNotNil(PulseMatcher.match([run], [activity("a", 0, 60, type: "city_run")])[run.id])
    }

    func testBackToBackSessionsKeepTheirOwnRecording() {
        let first = session(0, 60), second = session(60, 120)
        let matched = PulseMatcher.match([second, first], [activity("b", 58, 121), activity("a", -3, 62)])
        XCTAssertEqual(matched.mapValues(\.id), [first.id: "a", second.id: "b"])
    }

    func testAWorkoutLeftOpenKeepsItsStrengthRecording() {
        let open = session(0, 300)
        let recordings = [activity("walk", 90, 210, type: "walking"), activity("lift", 2, 60)]
        XCTAssertEqual(PulseMatcher.match([open], recordings)[open.id]?.id, "lift")
    }

    func testEqualOverlapsPreferTheNearerStartInAnyOrder() {
        let open = session(0, 300)
        let near = activity("z", 1, 61), far = activity("a", 100, 160)
        XCTAssertEqual(PulseMatcher.match([open], [near, far])[open.id]?.id, "z")
        XCTAssertEqual(PulseMatcher.match([open], [far, near])[open.id]?.id, "z")
    }

    func testMidnightAndTimeZonesDoNotMatter() {
        // Both sides are instants, so only the overlap counts, whatever day the watch files it under.
        let late = session(0, 60)
        var recording = activity("a", 0, 60)
        recording = PulseActivity(id: "a", day: 99, start: recording.start, type: recording.type, seconds: recording.seconds)
        XCTAssertNotNil(PulseMatcher.match([late], [recording])[late.id])
    }

    func testAnUnfinishedWorkoutHasNothingToCompare() {
        XCTAssertNil(Workout(startedAt: base).pulseSession)
    }

    func testZeroLengthWorkoutsNeverMatch() {
        let empty = session(10, 10)
        XCTAssertTrue(PulseMatcher.match([empty], [activity("a", 0, 60)]).isEmpty)
    }

    func testHeartSamplesSkipTheNulls() {
        let samples = PulseParser.heartRate(Data(#"{"heartRateValues":[[1800000000000,72],[1800000120000,null],[1800000240000,75],[5]]}"#.utf8))
        XCTAssertEqual(samples, [PulseHeartSample(time: base, bpm: 72), PulseHeartSample(time: base.addingTimeInterval(240), bpm: 75)])
        XCTAssertTrue(PulseParser.heartRate(Data(#"{"heartRateValues":null}"#.utf8)).isEmpty)
    }

    private func session(_ from: Double, _ to: Double, isRun: Bool = false) -> PulseMatcher.Session {
        .init(id: UUID(), start: base.addingTimeInterval(from * 60), end: base.addingTimeInterval(to * 60), isRun: isRun)
    }

    private func activity(_ id: String, _ from: Double, _ to: Double, type: String = "strength_training") -> PulseActivity {
        PulseActivity(id: id, day: 0, start: base.addingTimeInterval(from * 60), type: type, seconds: (to - from) * 60)
    }
}
