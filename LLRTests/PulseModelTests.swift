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
