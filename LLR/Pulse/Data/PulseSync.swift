import Foundation

/// One sync run: fetches every block that isn't settled, newest first, saving after each so an
/// interruption loses at most one request.
struct PulseSync {
    static let historyDays = 730
    static let pageSize = 100

    struct Outcome: Equatable {
        /// Set when the run stopped or skipped something; what was fetched before it is saved.
        var error: GarminError?
        /// False while older history is still to come.
        var isComplete: Bool
    }

    let client: GarminClient
    let files: PulseFiles
    var now: @Sendable () -> Date = { .now }

    func run(_ archive: PulseArchive, today: Int, onProgress: @Sendable (PulseArchive, Double) async -> Void) async throws -> (PulseArchive, Outcome) {
        var archive = archive
        let work = Self.pending(archive, today: today)
        var skipped: Set<PulseStream> = []
        var failure: GarminError?
        for (index, item) in work.enumerated() where !skipped.contains(item.stream) {
            do {
                let range = PulseStream.range(ofBlock: item.block)
                let settles = PulseStream.canSettle(item.block, today: today)
                let bodies: [Data]
                do {
                    bodies = try await fetch(item.stream, range.lowerBound, min(range.upperBound, today))
                } catch GarminError.server(let status) where settles && Self.isRefusal(status) {
                    // Garmin can refuse dates before the account existed, and would refuse them on every later sync too.
                    // Newest first is what makes "empty" safe: a wrong path has already failed on this stream's newest block.
                    bodies = []
                }
                // Raw first: a parser mistake is then fixable without asking Garmin again.
                try files.saveRaw(bodies, stream: item.stream, block: item.block)
                archive.replace(item.stream, in: range, with: bodies)
                if settles {
                    archive.settled[item.stream.rawValue, default: []].insert(item.block)
                }
                try files.save(archive)
                await onProgress(archive, Double(index + 1) / Double(work.count))
            } catch let error as GarminError {
                failure = error
                switch error {
                // One endpoint misbehaving shouldn't cost the others; anything else would fail them all too.
                case .server, .timedOut, .unreadable: skipped.insert(item.stream)
                default: return (archive, Outcome(error: error, isComplete: false))
                }
            }
        }
        if failure == nil {
            archive.lastSync = now()
            try files.save(archive)
        }
        return (archive, Outcome(error: failure, isComplete: failure == nil))
    }

    static func pending(_ archive: PulseArchive, today: Int) -> [(stream: PulseStream, block: Int)] {
        let blocks = PulseStream.block(of: today - historyDays)...PulseStream.block(of: today)
        return blocks.reversed().flatMap { block in
            // Both, because an earlier version settled blocks after only two days.
            PulseStream.allCases.filter { !archive.isSettled($0, block) || !PulseStream.canSettle(block, today: today) }.map { ($0, block) }
        }
    }

    /// The excluded codes are about the key, the timing or the rate, so the same dates may be answered later.
    private static func isRefusal(_ status: Int) -> Bool {
        (400..<500).contains(status) && ![401, 403, 408, 425, 429].contains(status)
    }

    private func fetch(_ stream: PulseStream, _ first: Int, _ last: Int) async throws -> [Data] {
        let start = PulseDate.string(first), end = PulseDate.string(last)
        let endpoint: GarminEndpoint
        switch stream {
        case .days: endpoint = .dailySummaries(start, end)
        case .nights: endpoint = .sleepSummaries(start, end)
        case .hrv: endpoint = .hrvSummaries(start, end)
        case .vo2: endpoint = .vo2max(start, end)
        case .activities: return try await activityPages(start, end)
        }
        return try await client.json(endpoint).map { [$0] } ?? []
    }

    private func activityPages(_ start: String, _ end: String) async throws -> [Data] {
        var pages: [Data] = []
        while let body = try await client.json(.activities(start, end, offset: pages.count * Self.pageSize, limit: Self.pageSize)) {
            pages.append(body)
            if PulseParser.count(body) < Self.pageSize { break }
        }
        return pages
    }
}
