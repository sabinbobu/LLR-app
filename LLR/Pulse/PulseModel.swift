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
    @ObservationIgnored private var lastAttempt = Date.distantPast

    init(files: PulseFiles = .live, credentials: GarminCredentialStore = GarminKeychain(),
         makeClient: @escaping @Sendable () -> GarminClient = { GarminClient() },
         now: @escaping @Sendable () -> Date = { .now }) {
        self.files = files
        self.credentials = credentials
        self.makeClient = makeClient
        self.now = now
        today = PulseDate.day(of: now())
        isConnected = !(credentials.value(GarminKeychain.keyAccount) ?? "").isEmpty
    }

    /// Call when the tab appears or the app returns to the foreground.
    func activate() async {
        await load()
        if isDue { start() }
    }

    /// Reads what is saved on the phone; never goes to the network.
    func load() async {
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
        guard let body = try await makeClient().json(.heartRate(PulseDate.string(activity.day))), isConnected else { return [] }
        // Only a finished day is final; today's would hide whatever the watch uploads later.
        if activity.day < today { try? files.saveHeartRate(body, on: activity.day) }
        return inside(body)
    }

    func refresh() async {
        start()
        await running?.value
    }

    /// iOS allows about 30 seconds and cancels the task when they are up; stopping the sync then
    /// loses nothing, because every finished block is already saved.
    func refreshInBackground() async {
        await load()
        await withTaskCancellationHandler {
            await refresh()
        } onCancel: {
            Task { @MainActor in self.running?.cancel() }
        }
    }

    func keyChanged(_ key: String) {
        running?.cancel()
        credentials.set(key, for: GarminKeychain.keyAccount)
        // A token from the old key would keep working and hide that the new key is wrong.
        credentials.set("", for: GarminKeychain.tokenAccount)
        isConnected = !key.isEmpty
        problem = nil
        lastAttempt = .distantPast
    }

    /// Removes the key and everything fetched with it.
    func disconnect() async {
        keyChanged("")
        // The cancelled sync may be mid-write; erasing before it ends could leave a file behind.
        await running?.value
        files.erase()
        archive = PulseArchive()
        metrics = PulseMetrics()
    }

    private var isDue: Bool {
        let sinceSync = archive.lastSync.map { now().timeIntervalSince($0) } ?? .infinity
        // The second limit stops a failing sync from retrying on every tab switch.
        return sinceSync > 3600 && now().timeIntervalSince(lastAttempt) > 300
    }

    private func start() {
        guard isConnected, isLoaded, running == nil else { return }
        lastAttempt = now()
        problem = nil
        progress = 0
        running = Task {
            await sync()
            progress = nil
            running = nil
        }
    }

    private func sync() async {
        let today = today
        do {
            let (synced, outcome) = try await PulseSync(client: makeClient(), files: files, now: now)
                .run(archive, today: today) { [weak self] archive, fraction in
                    let metrics = PulseMetrics.compute(archive, today: today)
                    await self?.show(archive, metrics, fraction)
                }
            guard !Task.isCancelled else { return }
            archive = synced
            problem = outcome.error?.localizedDescription
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            problem = error.localizedDescription
        }
    }

    private func show(_ archive: PulseArchive, _ metrics: PulseMetrics, _ fraction: Double) {
        guard isConnected, running?.isCancelled == false else { return }
        self.archive = archive
        self.metrics = metrics
        progress = fraction
    }
}
