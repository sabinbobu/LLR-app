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
        XCTAssertEqual(credentials.value(GarminKeychain.archiveKeyAccount) ?? "", "")
    }

    func testAnotherAccountsKeyReplacesEverything() async throws {
        let server = garmin(), credentials = StubCredentials(key: "k")
        server.route = history(restingHr: 50)
        let model = model(server, credentials: credentials)
        await model.refresh()
        let blocks = model.archive.days.count, all = server.requests.count
        try files.saveHeartRate(Data("[]".utf8), on: model.today - 3)
        server.route = history(restingHr: 60)
        model.keyChanged("other")
        await model.refresh()
        XCTAssertNil(model.problem)
        XCTAssertEqual(server.requests.count, 2 * all, "settled blocks are fetched again")
        XCTAssertEqual(server.tokenCalls, 2)
        XCTAssertEqual(model.archive.days.values.map(\.restingHr), Array(repeating: 60, count: blocks))
        XCTAssertNil(files.heartRate(on: model.today - 3))
        XCTAssertEqual(credentials.value(GarminKeychain.archiveKeyAccount), "other")
        await model.refresh()
        XCTAssertLessThanOrEqual(server.requests.count - 2 * all, 10, "once is enough")
    }

    func testARejectedKeyCostsNothing() async throws {
        let server = garmin(), credentials = StubCredentials(key: "k")
        server.route = history(restingHr: 50)
        let model = model(server, credentials: credentials)
        await model.refresh()
        let all = server.requests.count
        await model.refresh()
        let usual = server.requests.count - all, saved = model.archive
        try files.saveHeartRate(Data("[]".utf8), on: model.today - 3)
        server.tokenStatus = 401
        model.keyChanged("typo")
        await model.refresh()
        XCTAssertEqual(model.problem, GarminError.badKey.localizedDescription)
        XCTAssertEqual(model.archive, saved)
        XCTAssertEqual(files.load(), saved)
        XCTAssertNotNil(files.heartRate(on: model.today - 3))
        XCTAssertEqual(credentials.value(GarminKeychain.archiveKeyAccount), "k")
        server.tokenStatus = 200
        model.keyChanged("k")
        await model.refresh()
        XCTAssertEqual(server.requests.count, all + 2 * usual)
    }

    func testAnInstallWithoutARememberedKeyRefetchesNothing() async {
        let server = garmin()
        await model(server).refresh()
        let all = server.requests.count
        let credentials = StubCredentials(key: "k")
        await model(server, credentials: credentials).refresh()
        XCTAssertLessThanOrEqual(server.requests.count - all, 10)
        XCTAssertEqual(credentials.value(GarminKeychain.archiveKeyAccount), "k")
    }

    func testAnInstallWithoutARememberedKeyNoticesAnotherOneBeforeItsNextSync() async {
        let server = garmin()
        await model(server).refresh()
        let all = server.requests.count
        let model = model(server, credentials: StubCredentials(key: "k"))
        model.keyChanged("other")
        await model.refresh()
        XCTAssertEqual(server.requests.count, 2 * all)
    }

    func testLosingTheConnectionWhileANewKeyIsCheckedContinuesOnTheNextVisit() async {
        let server = garmin()
        let model = model(server, key: nil)
        model.keyChanged("k")
        server.failure = URLError(.networkConnectionLost)
        await model.activate()
        await finish(model)
        XCTAssertEqual(model.problem, GarminError.offline.localizedDescription)
        server.failure = nil
        await model.activate()
        await finish(model)
        XCTAssertNotNil(model.archive.lastSync)
    }

    func testANewKeyIsUsedAtOnceAndContinuesAfterAnInterruption() async {
        let server = garmin(), answer = server.route!
        let model = model(server)
        await model.refresh()
        let all = server.requests.count
        server.route = { [unowned server] url in
            if server.requests.count == all + 20 { server.failure = URLError(.networkConnectionLost) }
            return answer(url)
        }
        model.keyChanged("other")
        await model.activate()
        await finish(model)
        XCTAssertEqual(server.requests.count, all + 20, "within the hour of the old account's sync")
        XCTAssertNil(model.archive.lastSync)
        server.failure = nil
        await model.activate()
        await finish(model)
        XCTAssertNotNil(model.archive.lastSync)
        XCTAssertLessThanOrEqual(server.requests.count, 2 * all + 10, "finished blocks are not fetched a third time")
    }

    func testHeartRateIsNotAskedForWithAnotherAccountsKey() async throws {
        let server = garmin()
        let model = model(server)
        await model.refresh()
        let used = server.requests.count
        model.keyChanged("other")
        let samples = try await model.heartRate(during: PulseActivity(id: "a", day: model.today - 3, start: clock.now, seconds: 3600))
        XCTAssertTrue(samples.isEmpty)
        XCTAssertEqual(server.requests.count, used)
        XCTAssertNil(files.heartRate(on: model.today - 3))
    }

    func testTheDemoOpensWithoutAProblem() async {
        let model = PulseDemo.model()
        await model.activate()
        await finish(model)
        XCTAssertNil(model.problem)
        XCTAssertNotNil(model.archive.lastSync)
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

    func testPullingToRefreshAfterMidnightAsksForTheNewDay() async {
        let server = garmin()
        let model = model(server)
        await model.activate()
        await model.refresh()
        clock.advance(86_400)
        await model.refresh()
        let date = PulseDate.string(PulseDate.day(of: clock.now))
        XCTAssertTrue(server.requests.contains { $0.url!.absoluteString.contains("endDate=\(date)") })
    }

    func testMidnightDuringASyncLeavesTheMetricsOnTheNewDay() async {
        let server = garmin()
        let model = model(server)
        await model.activate()
        while server.requests.count < 5 { await Task.yield() }
        clock.advance(86_400)
        await model.load()
        await finish(model)
        XCTAssertEqual(model.metrics.days.last?.day, model.today)
    }

    func testOpeningTheAppDuringACutShortBackgroundRefreshStillSyncs() async {
        let server = garmin()
        let model = model(server)
        let refresh = Task { await model.refreshInBackground() }
        while server.requests.count < 5 { await Task.yield() }
        await model.activate()
        refresh.cancel()
        await refresh.value
        await finish(model)
        XCTAssertNotNil(model.archive.lastSync)
    }

    func testOpeningTheAppRightAfterACutShortBackgroundRefreshSyncs() async {
        let server = garmin()
        let model = model(server)
        let refresh = Task { await model.refreshInBackground() }
        while server.requests.count < 5 { await Task.yield() }
        refresh.cancel()
        await refresh.value
        await finish(model)
        XCTAssertNil(model.archive.lastSync)
        await model.activate()
        await finish(model)
        XCTAssertNotNil(model.archive.lastSync)
    }

    /// iOS drops the connection of a suspended app, so leaving mid-sync looks like losing the network.
    func testReturningAfterTheConnectionDroppedContinues() async {
        let server = garmin()
        let model = model(server)
        await model.activate()
        while server.requests.count < 5 { await Task.yield() }
        server.failure = URLError(.networkConnectionLost)
        await finish(model)
        XCTAssertEqual(model.problem, GarminError.offline.localizedDescription)
        server.failure = nil
        await model.activate()
        await finish(model)
        XCTAssertNotNil(model.archive.lastSync)
        XCTAssertNil(model.problem)
    }

    func testANewKeyMidSyncStartsANewSync() async {
        let server = garmin()
        let model = model(server)
        await model.activate()
        while server.requests.count < 5 { await Task.yield() }
        model.keyChanged("other")
        await model.activate()
        await finish(model)
        XCTAssertNotNil(model.archive.lastSync)
    }

    func testDisconnectingWhileSavedDataLoadsKeepsNothing() async throws {
        let today = PulseDate.day(of: clock.now)
        // An older parser version makes the load slow: it replays raw files, then saves.
        var saved = PulseArchive(parserVersion: 0)
        saved.days[today] = PulseDay(day: today, restingHr: 50)
        try files.save(saved)
        for block in 0..<200 { try files.saveRaw([Data("[]".utf8)], stream: .nights, block: block) }
        let model = model(garmin())
        let loading = Task { await model.load() }
        for _ in 0..<5 { await Task.yield() }
        await model.disconnect()
        await loading.value
        XCTAssertTrue(model.archive.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.folder.path))
    }

    func testHeartRateAskedForWithTheOldKeyIsDropped() async throws {
        let server = garmin()
        let start = clock.now.addingTimeInterval(-3 * 86_400)
        let ms = Int(start.timeIntervalSince1970 * 1000)
        let gate = DispatchSemaphore(value: 0)
        server.route = { _ in
            gate.wait()
            return StubReply(200, "{\"heartRateValues\":[[\(ms + 60_000),120]]}")
        }
        let model = model(server)
        let activity = PulseActivity(id: "a", day: PulseDate.day(of: start), start: start, seconds: 3600)
        let asked = Task { try await model.heartRate(during: activity) }
        while server.requests.isEmpty { await Task.yield() }
        model.keyChanged("other")
        gate.signal()
        let samples = try await asked.value
        XCTAssertTrue(samples.isEmpty)
        XCTAssertNil(files.heartRate(on: activity.day))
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

    /// Waits without calling `refresh`, which would start a sync by itself.
    private func finish(_ model: PulseModel) async {
        while model.progress != nil { await Task.yield() }
    }

    /// One day in every block, so a block that was not fetched again still shows the old account.
    private func history(restingHr: Int) -> @Sendable (String) -> StubReply {
        { url in
            guard url.contains("dailysummaries"), let start = url.components(separatedBy: "startDate=").last?.prefix(10) else { return StubReply(200, "[]") }
            return StubReply(200, #"{"data":[{"calendarDate":"\#(start)","heartRate":{"restingValue":\#(restingHr)}}]}"#)
        }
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
