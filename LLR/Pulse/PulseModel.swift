import Foundation
import Observation

/// What the Pulse screens show, and the one place a sync starts from. Shared because Settings
/// (connect, disconnect) and the tab must see the same state.
@MainActor @Observable
final class PulseModel {
    static let shared: PulseModel = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "PulseDemo") { return PulseDemo.model() }
        #endif
        return PulseModel()
    }()

    private(set) var archive = PulseArchive()
    private(set) var metrics = PulseMetrics()
    private(set) var today: Int
    private(set) var isLoaded = false
    private(set) var isConnected: Bool
    /// 0–1 while a sync runs, nil otherwise.
    private(set) var progress: Double?
    private(set) var problem: String?

    @ObservationIgnored private let files: PulseFiles
    @ObservationIgnored private let credentials: GarminCredentialStore
    @ObservationIgnored private let makeClient: @Sendable () -> GarminClient
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var lastAttempt = Date.distantPast
    /// The app was opened, or a sync asked for, while one was already running.
    @ObservationIgnored private var isWanted = false
    /// Counts key changes, so an answer to the previous key's request can be told apart.
    @ObservationIgnored private var connection = 0

    init(files: PulseFiles = .live, credentials: GarminCredentialStore = GarminKeychain(),
         makeClient: @escaping @Sendable () -> GarminClient = { GarminClient() },
         now: @escaping @Sendable () -> Date = { .now }) {
        self.files = files
        self.credentials = credentials
        self.makeClient = makeClient
        self.now = now
        today = PulseDate.day(of: now())
        let key = credentials.value(GarminKeychain.keyAccount) ?? ""
        isConnected = !key.isEmpty
        // Installs from before this was remembered: what they have was fetched with the key they have.
        if !key.isEmpty, credentials.value(GarminKeychain.archiveKeyAccount) == nil { credentials.set(key, for: GarminKeychain.archiveKeyAccount) }
    }

    /// Call when the tab appears or the app returns to the foreground.
    func activate() async {
        await load()
        if running != nil || isDue { start() }
    }

    /// Reads what is saved on the phone; never goes to the network.
    func load() async {
        let task = loading ?? Task {
            await read()
            loading = nil
        }
        loading = task
        await task.value
    }

    private func read() async {
        let current = PulseDate.day(of: now())
        if !isLoaded || current != today {
            let files = files, known = isLoaded ? archive : nil
            let (loaded, computed) = await Task.detached {
                let archive = known ?? files.load()
                return (archive, PulseMetrics.compute(archive, today: current))
            }.value
            // A sync that started meanwhile has newer data than this.
            if running == nil { (archive, metrics) = (loaded, computed) }
            today = current
            isLoaded = true
        }
    }

    /// Fetched when a workout is opened, not during sync: a request per day would use up the budget.
    func heartRate(during activity: PulseActivity) async throws -> [PulseHeartSample] {
        func inside(_ body: Data) -> [PulseHeartSample] {
            PulseParser.heartRate(body).filter { $0.time >= activity.start && $0.time <= activity.end }
        }
        if let saved = files.heartRate(on: activity.day) { return inside(saved) }
        guard !credentials.hasNewKey else { return [] }
        let asked = connection
        guard let body = try await makeClient().json(.heartRate(PulseDate.string(activity.day))), asked == connection else { return [] }
        // Only a finished day is final; today's would hide whatever the watch uploads later.
        if activity.day < today { try? files.saveHeartRate(body, on: activity.day) }
        return inside(body)
    }

    func refresh() async {
        // The app may have been open since yesterday.
        await load()
        start()
        while let sync = running { await sync.value }
    }

    /// iOS allows about 30 seconds and cancels the task when they are up; stopping the sync then
    /// loses nothing, because every finished block is already saved.
    func refreshInBackground() async {
        await load()
        if running == nil { start() }
        let sync = running
        await withTaskCancellationHandler {
            await sync?.value
        } onCancel: {
            sync?.cancel()
        }
    }

    func keyChanged(_ key: String) {
        connection += 1
        running?.cancel()
        credentials.set(key, for: GarminKeychain.keyAccount)
        // It still opens the old account, so it must not outlive its key.
        credentials.set("", for: GarminKeychain.tokenAccount)
        isConnected = !key.isEmpty
        problem = nil
        lastAttempt = .distantPast
    }

    /// Removes the key and everything fetched with it.
    func disconnect() async {
        keyChanged("")
        // The load or the cancelled sync may be mid-write; erasing before they end could leave a file behind.
        await loading?.value
        await running?.value
        files.erase()
        credentials.set("", for: GarminKeychain.archiveKeyAccount)
        archive = PulseArchive()
        metrics = PulseMetrics()
    }

    private var isDue: Bool {
        let sinceSync = archive.lastSync.map { now().timeIntervalSince($0) } ?? .infinity
        // The second limit stops a failing sync from retrying on every tab switch.
        return (sinceSync > 3600 || credentials.hasNewKey) && now().timeIntervalSince(lastAttempt) > 300
    }

    private func start() {
        guard isConnected, isLoaded else { return }
        guard running == nil else {
            isWanted = true
            return
        }
        isWanted = false
        lastAttempt = now()
        problem = nil
        progress = 0
        running = Task { [day = today] in
            let isInterrupted = await sync(today: day)
            // Midnight passed meanwhile: the sync's own metrics end on the day it started.
            if today != day { metrics = PulseMetrics.compute(archive, today: today) }
            progress = nil
            running = nil
            guard isInterrupted else { return }
            lastAttempt = .distantPast
            if isWanted { start() }
        }
    }

    /// True when it was cut off rather than answered: cancelled, or offline, which is also how iOS
    /// ends the requests of an app it suspended. Those continue on the next visit without a wait.
    private func sync(today: Int) async -> Bool {
        do {
            let client = makeClient(), key = credentials.value(GarminKeychain.keyAccount) ?? ""
            // A new key may be another account's, whose data must not join what is here. Garmin has to
            // accept it before anything is fetched again, so a mistyped key costs nothing.
            if credentials.hasNewKey {
                try await client.renew()
                try Task.checkCancellation()
                try files.startOver(&archive)
                credentials.set(key, for: GarminKeychain.archiveKeyAccount)
            }
            let (synced, outcome) = try await PulseSync(client: client, files: files, now: now)
                .run(archive, today: today) { [weak self] archive, fraction in
                    let metrics = PulseMetrics.compute(archive, today: today)
                    await self?.show(archive, metrics, fraction)
                }
            guard !Task.isCancelled else { return true }
            archive = synced
            problem = outcome.error?.localizedDescription
            return outcome.error == .offline
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return true }
            problem = error.localizedDescription
            return (error as? GarminError) == .offline
        }
    }

    private func show(_ archive: PulseArchive, _ metrics: PulseMetrics, _ fraction: Double) {
        guard isConnected, running?.isCancelled == false else { return }
        self.archive = archive
        self.metrics = metrics
        progress = fraction
    }
}
