import XCTest
@testable import LLR

/// Invented values in the structure Garmin-mcp documents; this repo is public, so no captured data.
final class PulseParserTests: XCTestCase {
    func testDays() {
        let rows = PulseParser.days(Data(#"""
        {"data":[{"calendarDate":"2026-03-02","movement":{"steps":{"value":8123}},"intensityMinutes":{"moderate":12,"vigorous":30},
        "heartRate":{"restingValue":50},"stress":{"avgLevel":27},"bodyBattery":{"maxValue":88,"minValue":21},"calories":{"burnedActive":640.4}},
        {"calendarDate":"2026-03-03"},{"calendarDate":"2026-02-31"},{"steps":1}]}
        """#.utf8))
        XCTAssertEqual(rows, [
            PulseDay(day: day("2026-03-02"), steps: 8123, moderateMinutes: 12, vigorousMinutes: 30, restingHr: 50, stress: 27,
                     batteryHigh: 88, batteryLow: 21, activeKcal: 640),
            PulseDay(day: day("2026-03-03")),
        ])
    }

    func testNightTimesAreMinutesFromLocalMidnight() throws {
        let midnight = Double(day("2026-03-02")) * 86_400_000
        let body = """
        [{"calendarDate":"2026-03-02","sleepStartTimestampGMT":\(midnight - 9_000_000),"sleepEndTimestampGMT":\(midnight + 18_000_000),
        "sleepStartTimestampLocal":\(midnight - 1_800_000),"sleepEndTimestampLocal":\(midnight + 25_200_000),"sleepTimeSeconds":25200,
        "deepSleepSeconds":5400,"lightSleepSeconds":14400,"remSleepSeconds":5400,"awakeSleepSeconds":1800,
        "averageRespirationValue":14,"sleepScores":{"overall":{"value":81}}},
        {"calendarDate":"2026-03-03","sleepStartTimestampGMT":null}]
        """
        let rows = PulseParser.nights(Data(body.utf8))
        XCTAssertEqual(rows.count, 1, "a night with no start was not slept in the watch")
        let night = try XCTUnwrap(rows.first)
        XCTAssertEqual(night.minutes, 420)
        XCTAssertEqual(night.score, 81)
        XCTAssertEqual(night.bedtime, -30)
        XCTAssertEqual(night.wake, 420)
        XCTAssertEqual((night.deep ?? 0) + (night.light ?? 0) + (night.rem ?? 0), 420)
    }

    func testHrvAndVo2() {
        let hrv = PulseParser.hrv(Data(#"{"hrvSummaries":[{"calendarDate":"2026-03-02","lastNightAvg":61,"weeklyAvg":58,"baseline":{"balancedLow":50,"balancedUpper":70},"status":"BALANCED"},{"calendarDate":"2026-03-03","lastNightAvg":null}]}"#.utf8))
        XCTAssertEqual(hrv, [PulseHrv(day: day("2026-03-02"), lastNight: 61, weekly: 58, garminLow: 50, garminHigh: 70, status: "BALANCED"),
                             PulseHrv(day: day("2026-03-03"))])
        let vo2 = PulseParser.vo2(Data(#"[{"generic":{"calendarDate":"2026-03-02","sport":"RUNNING","vo2MaxPreciseValue":48.6,"vo2MaxValue":49},"cycling":null},{"generic":null}]"#.utf8))
        XCTAssertEqual(vo2, [PulseVo2(day: day("2026-03-02"), sport: "running", value: 48.6)])
    }

    func testActivity() throws {
        let row = try XCTUnwrap(PulseParser.activities(Data(activityPage(ids: [7]).utf8)).first)
        XCTAssertEqual(row.id, "7")
        XCTAssertEqual(row.day, day("2026-03-02"))
        XCTAssertEqual(row.start, Date(timeIntervalSince1970: Double(day("2026-03-02")) * 86_400 + 17 * 3600))
        XCTAssertEqual(row.type, "running")
        XCTAssertEqual(row.end.timeIntervalSince(row.start), 1800)
        XCTAssertEqual(row.zones, [60, 120, nil, nil, nil])
    }

    func testUnexpectedBodiesGiveNoRows() {
        for body in ["", "null", "[]", "{}", "[{\"any\":1}]", "\"x\"", "3", "<html>", "{\"data\":{}}"] {
            let data = Data(body.utf8)
            XCTAssertTrue(PulseParser.days(data).isEmpty, body)
            XCTAssertTrue(PulseParser.nights(data).isEmpty, body)
            XCTAssertTrue(PulseParser.hrv(data).isEmpty, body)
            XCTAssertTrue(PulseParser.activities(data).isEmpty, body)
            XCTAssertTrue(PulseParser.vo2(data).isEmpty, body)
        }
    }

    func testBooleansAndHugeNumbersAreNotMeasurements() {
        let rows = PulseParser.days(Data(#"{"data":[{"calendarDate":"2026-03-02","movement":{"steps":{"value":1e300}},"stress":{"avgLevel":true}}]}"#.utf8))
        XCTAssertEqual(rows, [PulseDay(day: day("2026-03-02"))])
    }

    func testNegativeSentinelsAreGaps() {
        let rows = PulseParser.days(Data(#"{"data":[{"calendarDate":"2026-03-02","movement":{"steps":{"value":0}},"stress":{"avgLevel":-1},"bodyBattery":{"maxValue":-2}}]}"#.utf8))
        XCTAssertEqual(rows, [PulseDay(day: day("2026-03-02"), steps: 0)])
        let samples = PulseParser.heartRate(Data(#"{"heartRateValues":[[1772409600000,-1],[1772409720000,null],[1772409840000,61]]}"#.utf8))
        XCTAssertEqual(samples.map(\.bpm), [61])
    }

    func testDatesRoundTripAndKnowTheirWeekday() {
        for text in ["1970-01-01", "2024-02-29", "2026-12-21", "2026-03-29"] { XCTAssertEqual(PulseDate.string(day(text)), text) }
        XCTAssertNil(PulseDate.number("2026-1-1"))
        XCTAssertEqual(PulseDate.weekday(day("2026-12-21")), 0) // a Monday
        let bucharest = TimeZone(identifier: "Europe/Bucharest")!
        // 22:30 UTC is already the next day in Bucharest.
        XCTAssertEqual(PulseDate.day(of: Date(timeIntervalSince1970: Double(day("2026-12-20")) * 86_400 + 81_000), in: bucharest), day("2026-12-21"))
        XCTAssertEqual(PulseDate.day(of: PulseDate.date(day("2026-03-29"), in: bucharest), in: bucharest), day("2026-03-29"))
    }
}

final class PulseSyncTests: XCTestCase {
    private var files: PulseFiles!
    private let today = day("2026-12-21")

    override func setUp() {
        files = PulseFiles(folder: .temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
    }

    override func tearDown() { files.erase() }

    func testFirstRunCoversTwoYearsAndSettlesOldBlocks() async throws {
        let (archive, outcome, server) = try await sync(PulseArchive())
        XCTAssertEqual(outcome, .init(error: nil, isComplete: true))
        XCTAssertNotNil(archive.lastSync)
        XCTAssertLessThanOrEqual(server.requests.count, 150, "a first sync should fit one run's budget")
        // A second run the same day only asks for what can still change.
        let (_, _, again) = try await sync(archive)
        XCTAssertLessThanOrEqual(again.requests.count, 10)
    }

    func testNewestDataComesFirst() async throws {
        let (_, _, server) = try await sync(PulseArchive())
        XCTAssertTrue(server.requests[0].url!.absoluteString.contains("endDate=2026-12-21"))
    }

    func testAStoppedSyncResumesWithoutRefetching() async throws {
        let (partial, stopped, first) = try await sync(PulseArchive(), budget: 40)
        XCTAssertEqual(stopped, .init(error: .budgetSpent, isComplete: false))
        XCTAssertNil(partial.lastSync)
        XCTAssertEqual(files.load(), partial, "what arrived is on disk")
        let (_, done, second) = try await sync(files.load())
        XCTAssertTrue(done.isComplete)
        let refetched = Set(first.requests.map(\.url)).intersection(second.requests.map(\.url))
        XCTAssertLessThanOrEqual(refetched.count, 10)
    }

    func testThreeWeeksClosedLeavesNoGap() async throws {
        let (archive, _, _) = try await sync(PulseArchive())
        let later = today + 21
        let blocks = PulseSync.pending(archive, today: later).filter { $0.stream == .nights }.map(\.block)
        let covered = Set(blocks.flatMap { Array(PulseStream.range(ofBlock: $0)) })
        XCTAssertTrue(Set(today - PulseStream.settleDays...later).isSubset(of: covered))
    }

    func testOneBrokenEndpointDoesNotCostTheOthers() async throws {
        let (archive, outcome, _) = try await sync(PulseArchive()) { url in url.contains("/hrv-service/") ? StubReply(404) : nil }
        XCTAssertEqual(outcome, .init(error: .server(404), isComplete: false))
        XCTAssertTrue(archive.settled["hrv"] == nil)
        XCTAssertFalse(archive.settled["nights", default: []].isEmpty)
    }

    func testAnEndpointThatTimesOutDoesNotCostTheOthers() async throws {
        let (archive, outcome) = try await sync(PulseArchive(), failing: "/hrv-service/", with: URLError(.timedOut))
        XCTAssertEqual(outcome, .init(error: .timedOut, isComplete: false))
        XCTAssertNil(archive.settled["hrv"])
        XCTAssertFalse(archive.settled["activities", default: []].isEmpty)
    }

    func testAnUnreadableEndpointKeepsItsRowsAndDoesNotCostTheOthers() async throws {
        var saved = PulseArchive()
        saved.nights[today] = PulseNight(day: today, start: .distantPast, minutes: 420)
        let (archive, outcome) = try await sync(saved, failing: "/sleep-service/", with: GarminError.unreadable)
        XCTAssertEqual(outcome, .init(error: .unreadable, isComplete: false))
        XCTAssertEqual(archive.nights, saved.nights)
        XCTAssertNil(archive.settled["nights"])
        XCTAssertFalse(archive.settled["hrv", default: []].isEmpty)
        XCTAssertNil(archive.lastSync)
    }

    func testOldHistoryGarminRefusesCountsAsEmpty() async throws {
        let joined = PulseStream.range(ofBlock: PulseStream.block(of: day("2026-03-02"))).lowerBound
        let garmin: @Sendable (String) -> StubReply? = { url in
            if lastDay(url) < joined { return StubReply(400) }
            return url.contains("/usersummary-service/") ? StubReply(200, #"{"data":[{"calendarDate":"\#(url.suffix(10))"}]}"#) : nil
        }
        let (archive, outcome, _) = try await sync(PulseArchive(), route: garmin)
        XCTAssertEqual(outcome, .init(error: nil, isComplete: true))
        XCTAssertNotNil(archive.lastSync)
        XCTAssertEqual(archive.days.count, PulseStream.block(of: today) - PulseStream.block(of: joined) + 1, "one row per block since joining")
        let (_, _, again) = try await sync(archive, route: garmin)
        XCTAssertFalse(again.requests.contains { lastDay($0.url!.absoluteString) < joined })
    }

    func testARefusedRecentBlockIsStillAnError() async throws {
        let oldest = PulseStream.block(of: today - PulseSync.historyDays)
        // The newest block, then the one before it, which ended too recently to settle.
        for last in [today, PulseStream.range(ofBlock: PulseStream.block(of: today) - 1).upperBound] {
            let (archive, outcome, _) = try await sync(PulseArchive()) { url in
                url.contains("/hrv-service/") && lastDay(url) == last ? StubReply(400) : nil
            }
            XCTAssertEqual(outcome, .init(error: .server(400), isComplete: false))
            XCTAssertNil(archive.lastSync)
            XCTAssertNil(archive.settled["hrv"])
            for stream in PulseStream.allCases where stream != .hrv { XCTAssertTrue(archive.isSettled(stream, oldest), stream.rawValue) }
        }
    }

    func testAnOldBlockThatFailsForAnotherReasonIsNotSettled() async throws {
        let oldest = PulseStream.block(of: today - PulseSync.historyDays), last = PulseStream.range(ofBlock: oldest).upperBound
        for status in [403, 408, 425, 500] {
            let (archive, outcome, _) = try await sync(PulseArchive()) { url in
                url.contains("/hrv-service/") && lastDay(url) == last ? StubReply(status) : nil
            }
            XCTAssertEqual(outcome, .init(error: .server(status), isComplete: false))
            XCTAssertFalse(archive.isSettled(.hrv, oldest), "\(status)")
        }
    }

    func testANightUploadedTenDaysAfterItsBlockEndedArrives() async throws {
        let night = PulseStream.range(ofBlock: PulseStream.block(of: day("2026-03-02"))).upperBound
        let (before, _, _) = try await sync(PulseArchive(), on: night + 9)
        let (after, _, _) = try await sync(before, on: night + 10) { url in
            guard url.contains("/sleep-service/"), lastDay(url) == night else { return nil }
            return StubReply(200, #"[{"calendarDate":"\#(PulseDate.string(night))","sleepStartTimestampGMT":\#(night * 86_400_000)}]"#)
        }
        XCTAssertNotNil(after.nights[night])
    }

    func testABlockSettledTooEarlyIsAskedAgain() {
        // What the version that waited only two days left behind.
        let block = PulseStream.block(of: today) - 1, end = PulseStream.range(ofBlock: block).upperBound
        var archive = PulseArchive()
        for stream in PulseStream.allCases { archive.settled[stream.rawValue] = [block] }
        XCTAssertEqual(PulseSync.pending(archive, today: end + 14).filter { $0.block == block }.count, PulseStream.allCases.count)
        XCTAssertFalse(PulseSync.pending(archive, today: end + 15).contains { $0.block == block })
    }

    func testADeletedActivityDisappears() async throws {
        var archive = PulseArchive()
        let range = PulseStream.range(ofBlock: PulseStream.block(of: day("2026-03-02")))
        archive.replace(.activities, in: range, with: [Data(activityPage(ids: [1, 2]).utf8)])
        archive.replace(.activities, in: range, with: [Data(activityPage(ids: [2]).utf8)])
        XCTAssertEqual(Array(archive.activities.keys), ["2"])
    }

    func testActivitiesArePaged() async throws {
        let full = activityPage(ids: Array(1...100)), rest = activityPage(ids: Array(101...130))
        let (archive, _, _) = try await sync(PulseArchive()) { url in
            guard url.contains("/activitylist-service/"), url.contains("startDate=\(PulseDate.string(PulseStream.range(ofBlock: PulseStream.block(of: day("2026-03-02"))).lowerBound))") else { return nil }
            return StubReply(200, url.contains("start=0&") ? full : rest)
        }
        XCTAssertEqual(archive.activities.count, 130)
    }

    func testAnOlderParsersArchiveIsRebuiltFromRaw() throws {
        let block = PulseStream.block(of: day("2026-03-02"))
        try files.saveRaw([Data(activityPage(ids: [5]).utf8)], stream: .activities, block: block)
        try files.save(PulseArchive(parserVersion: 0, settled: ["activities": [block]]))
        let loaded = files.load()
        XCTAssertEqual(Array(loaded.activities.keys), ["5"])
        XCTAssertTrue(loaded.isSettled(.activities, block))
        XCTAssertEqual(loaded.parserVersion, PulseParser.version)
    }

    func testReplayKeepsRowsWhoseRawFilesAreMissingOrDamaged() throws {
        let block = PulseStream.block(of: day("2026-03-02")), raw = files.folder.appending(path: "raw/activities")
        var old = PulseArchive()
        old.replace(.activities, in: PulseStream.range(ofBlock: block), with: [Data(activityPage(ids: [1, 2]).utf8)])
        old.settled = ["activities": [block]]
        old.parserVersion = 0
        func load() throws -> PulseArchive {
            try files.save(old)
            return files.load()
        }
        let missing = try load()
        XCTAssertEqual(missing.activities, old.activities)
        XCTAssertTrue(missing.isSettled(.activities, block), "an empty answer leaves no raw file either")

        try FileManager.default.createDirectory(at: raw.appending(path: "\(block)"), withIntermediateDirectories: true)
        let empty = try load()
        XCTAssertEqual(empty.activities, old.activities)
        XCTAssertFalse(empty.isSettled(.activities, block), "fetched again")

        try files.saveRaw([Data(activityPage(ids: [1]).utf8), Data(#"[{"activityId":2,"#.utf8)], stream: .activities, block: block)
        let truncated = try load()
        XCTAssertEqual(truncated.activities, old.activities)
        XCTAssertFalse(truncated.isSettled(.activities, block))
    }

    func testACorruptArchiveStartsEmpty() throws {
        try files.save(PulseArchive())
        try Data("garbage".utf8).write(to: files.folder.appending(path: "archive.json"))
        XCTAssertEqual(files.load(), PulseArchive())
    }

    func testFilesStayOutOfBackups() throws {
        try files.save(PulseArchive())
        XCTAssertEqual(try files.folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    private func sync(_ archive: PulseArchive, failing path: String, with error: Error) async throws -> (PulseArchive, PulseSync.Outcome) {
        let clock = StubClock()
        let server = StubGarmin(clock: clock, replies: [], tokenStatus: 200)
        server.route = { _ in StubReply(200, "[]") }
        let client = GarminClient(credentials: StubCredentials(key: "k"), transport: { request in
            if request.url!.path().contains(path) { throw error }
            return try server.respond(to: request)
        }, now: { clock.now }, sleep: { clock.sleep($0) })
        return try await PulseSync(client: client, files: files).run(archive, today: today) { _, _ in }
    }

    private func sync(_ archive: PulseArchive, on date: Int? = nil, budget: Int = 150,
                      route: @escaping @Sendable (String) -> StubReply? = { _ in nil }) async throws -> (PulseArchive, PulseSync.Outcome, StubGarmin) {
        let clock = StubClock()
        let server = StubGarmin(clock: clock, replies: [], tokenStatus: 200)
        server.route = { route($0) ?? StubReply(200, "[]") }
        let client = GarminClient(credentials: StubCredentials(key: "k"), options: .init(budget: budget),
                                  transport: { try server.respond(to: $0) }, now: { clock.now }, sleep: { clock.sleep($0) })
        let (result, outcome) = try await PulseSync(client: client, files: files).run(archive, today: date ?? today) { _, _ in }
        return (result, outcome, server)
    }
}

func day(_ text: String) -> Int { PulseDate.number(text)! }

/// Every sync request ends with the last date it asks for, in the path or the query.
private func lastDay(_ url: String) -> Int { day(String(url.suffix(10))) }

private func activityPage(ids: [Int]) -> String {
    let items = ids.map {
        #"{"activityId":\#($0),"startTimeLocal":"2026-03-02 19:00:00","startTimeGMT":"2026-03-02 17:00:00","activityType":{"typeKey":"running"},"activityName":"Run","duration":1800,"distance":5000,"averageHR":150,"maxHR":170,"calories":400,"hrTimeInZone_1":60,"hrTimeInZone_2":120}"#
    }
    return "[\(items.joined(separator: ","))]"
}
