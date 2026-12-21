import XCTest
@testable import LLR

@MainActor
final class PulseModelTests: XCTestCase {
    private let clock = StubClock()
    private var files: PulseFiles!

    override func setUp() async throws {
        files = PulseFiles(folder: .temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
    }

    override func tearDown() async throws { files.erase() }

    func testWithoutAKeyNothingIsRequested() async {
        let server = garmin()
        let model = model(server, key: nil)
        await model.activate()
        await model.refresh()
        XCTAssertFalse(model.isConnected)
        XCTAssertTrue(server.requests.isEmpty)
    }

    func testConnectingThenOpeningTheTabSyncs() async {
        let server = garmin()
        let model = model(server, key: nil)
        await model.activate()
        model.keyChanged("k")
        await model.activate()
        await model.refresh()
        XCTAssertNotNil(model.archive.lastSync)
        XCTAssertEqual(model.archive.days.count, 1)
        XCTAssertFalse(model.metrics.days.isEmpty)
        XCTAssertNil(model.progress)
        XCTAssertNil(model.problem)
    }

    func testReopeningWithinTheHourDoesNotSyncAgain() async {
        let server = garmin()
        let model = model(server)
        await model.activate()
        await model.refresh()
        let used = server.requests.count
        await model.activate()
        XCTAssertNil(model.progress)
        XCTAssertEqual(server.requests.count, used)
    }

    func testAFailureIsShownAndNotRetriedOnEveryVisit() async {
        let server = garmin(status: 403)
        let model = model(server, tokenStatus: 401)
        await model.activate()
        await model.refresh()
        XCTAssertEqual(model.problem, GarminError.badKey.localizedDescription)
        await model.activate()
        XCTAssertNil(model.progress)
    }

    func testDisconnectErasesEverythingEvenMidSync() async {
        let server = garmin()
        let credentials = StubCredentials(key: "k")
        let model = model(server, credentials: credentials)
        await model.activate()
        await model.disconnect()
        XCTAssertFalse(model.isConnected)
        XCTAssertTrue(model.archive.isEmpty)
        XCTAssertNil(model.progress)
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.folder.path))
        XCTAssertEqual(credentials.value(GarminKeychain.keyAccount) ?? "", "")
    }

    func testSavedDataShowsBeforeAnySync() async throws {
        var saved = PulseArchive()
        saved.days[PulseDate.day(of: clock.now)] = PulseDay(day: PulseDate.day(of: clock.now), restingHr: 50)
        saved.lastSync = clock.now
        try files.save(saved)
        let server = garmin()
        let model = model(server)
        await model.activate()
        XCTAssertEqual(model.archive, saved)
        XCTAssertTrue(server.requests.isEmpty)
    }

    func testHeartRateIsCutToTheSessionAndFetchedOnceForAPastDay() async throws {
        let server = garmin()
        let start = clock.now.addingTimeInterval(-3 * 86_400)
        let ms = Int(start.timeIntervalSince1970 * 1000)
        server.route = { _ in StubReply(200, "{\"heartRateValues\":[[\(ms - 60_000),60],[\(ms + 60_000),120],[\(ms + 7_200_000),70]]}") }
        let model = model(server)
        let activity = PulseActivity(id: "a", day: PulseDate.day(of: start), start: start, seconds: 3600)
        let first = try await model.heartRate(during: activity)
        XCTAssertEqual(first.map(\.bpm), [120])
        let used = server.requests.count
        let second = try await model.heartRate(during: activity)
        XCTAssertEqual(second, first)
        XCTAssertEqual(server.requests.count, used)
    }

    func testACutShortBackgroundRefreshKeepsWhatArrived() async {
        let server = garmin()
        let model = model(server)
        let refresh = Task { await model.refreshInBackground() }
        while server.requests.count < 5 { await Task.yield() }
        refresh.cancel()
        await refresh.value
        XCTAssertNil(model.progress)
        XCTAssertNil(model.problem)
        XCTAssertFalse(files.load().isEmpty)
    }

    func testTheNextBackgroundRunAimsForTheMorning() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        func next(_ hour: Int) -> Int {
            let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: hour))!
            return calendar.component(.hour, from: PulseBackground.nextRun(after: now, calendar: calendar))
        }
        XCTAssertEqual([next(22), next(3), next(9)], [6, 6, 13])
    }

    private func garmin(status: Int = 200) -> StubGarmin {
        let server = StubGarmin(clock: clock, replies: [], tokenStatus: 200)
        let date = PulseDate.string(PulseDate.day(of: clock.now))
        server.route = { url in
            url.contains("endDate=\(date)") && !url.contains("sleep") && !url.contains("hrv") && !url.contains("activit")
                ? StubReply(status, #"{"data":[{"calendarDate":"\#(date)","heartRate":{"restingValue":50}}]}"#) : StubReply(status, "[]")
        }
        return server
    }

    private func model(_ server: StubGarmin, key: String? = "k", tokenStatus: Int = 200, credentials: StubCredentials? = nil) -> PulseModel {
        let clock = clock
        let credentials = credentials ?? StubCredentials(key: key)
        return PulseModel(files: files, credentials: credentials, makeClient: {
            GarminClient(credentials: credentials, transport: { request in
                if tokenStatus != 200 { return (Data(), HTTPURLResponse(url: request.url!, statusCode: tokenStatus, httpVersion: nil, headerFields: nil)!) }
                return try server.respond(to: request)
            }, now: { clock.now }, sleep: { try Task.checkCancellation(); clock.sleep($0) })
        }, now: { clock.now })
    }
}
