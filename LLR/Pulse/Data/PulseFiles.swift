import Foundation

/// Disk side of the archive: `archive.json` plus the raw responses it was parsed from.
struct PulseFiles: Sendable {
    let folder: URL
    // The app's own container, not the App Group the workout store sits in: no extension needs health data.
    static let live = PulseFiles(folder: .applicationSupportDirectory.appending(path: "Pulse", directoryHint: .isDirectory))

    private var archiveURL: URL { folder.appending(path: "archive.json") }
    private var rawFolder: URL { folder.appending(path: "raw", directoryHint: .isDirectory) }

    /// An unreadable archive starts empty and the next sync refetches it. An older parser's is replayed from raw.
    func load() -> PulseArchive {
        guard let data = try? Data(contentsOf: archiveURL),
              var archive = try? JSONDecoder().decode(PulseArchive.self, from: data) else { return PulseArchive() }
        if archive.parserVersion != PulseParser.version {
            replay(into: &archive)
            archive.parserVersion = PulseParser.version
            try? save(archive)
        }
        return archive
    }

    func save(_ archive: PulseArchive) throws {
        try prepare(folder)
        try JSONEncoder().encode(archive).write(to: archiveURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func saveRaw(_ bodies: [Data], stream: PulseStream, block: Int) throws {
        let target = rawFolder.appending(path: "\(stream.rawValue)/\(block)", directoryHint: .isDirectory)
        // Fewer pages than last time must not leave an old page behind for a replay to pick up.
        try? FileManager.default.removeItem(at: target)
        guard !bodies.isEmpty else { return }
        try prepare(folder)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        for (page, body) in bodies.enumerated() {
            try body.write(to: target.appending(path: "\(page).json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func heartRate(on day: Int) -> Data? { try? Data(contentsOf: heartRateURL(day)) }

    func saveHeartRate(_ body: Data, on day: Int) throws {
        try prepare(folder)
        try FileManager.default.createDirectory(at: heartRateURL(day).deletingLastPathComponent(), withIntermediateDirectories: true)
        try body.write(to: heartRateURL(day), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Has every block fetched again. Rows stay until then; the cached heart rate can't, as no sync replaces it.
    func startOver(_ archive: inout PulseArchive) throws {
        archive.settled = [:]
        // The last sync was the old key's; with it set, a refetch that is cut off would wait out the hour.
        archive.lastSync = nil
        try? FileManager.default.removeItem(at: folder.appending(path: "heartrate"))
        try save(archive)
    }

    private func heartRateURL(_ day: Int) -> URL { folder.appending(path: "heartrate/\(day).json") }

    func replay(into archive: inout PulseArchive) {
        for stream in PulseStream.allCases {
            for block in contents(rawFolder.appending(path: stream.rawValue)) {
                guard let number = Int(block.lastPathComponent) else { continue }
                let pages = contents(block)
                let bodies = pages.compactMap { try? Data(contentsOf: $0) }.filter(Self.isJSON)
                // Damaged raw files must not cost the rows already parsed from them; ask Garmin again instead.
                guard !pages.isEmpty, bodies.count == pages.count else {
                    archive.settled[stream.rawValue]?.remove(number)
                    continue
                }
                archive.replace(stream, in: PulseStream.range(ofBlock: number), with: bodies)
            }
        }
    }

    private static func isJSON(_ body: Data) -> Bool {
        (try? JSONSerialization.jsonObject(with: body, options: .fragmentsAllowed)) != nil
    }

    func erase() { try? FileManager.default.removeItem(at: folder) }

    private func contents(_ url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
    }

    /// Kept out of backups: it is health data, and Garmin can always supply it again.
    private func prepare(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var target = url
        try target.setResourceValues(values)
    }
}
