import SwiftData
import SwiftUI

/// What the watch recorded during this workout. Draws nothing without a matching recording, so
/// people without a Garmin never see it.
struct PulseSessionCard: View {
    let workout: Workout
    var model = PulseModel.shared
    @Environment(\.modelContext) private var context
    @State private var activity: PulseActivity?
    @State private var samples: [PulseHeartSample] = []
    @State private var failed = false

    var body: some View {
        // A container that always exists: `.task` on an empty view would never run.
        VStack(alignment: .leading, spacing: 12) {
            if let activity {
                Label("From your watch", systemImage: "applewatch").font(.headline)
                HStack(alignment: .top, spacing: 24) {
                    if let average = activity.averageHr { stat("Average", "\(average) bpm") }
                    if let max = activity.maxHr { stat("Highest", "\(max) bpm") }
                    if let load = model.metrics.sessionLoads[activity.id] { stat("Load", "\(Int(load.rounded()))") }
                }
                if samples.count > 1 {
                    PulseSessionChart(samples: samples, sets: workout.completedSets.compactMap(\.completedAt))
                } else if failed {
                    Text("Couldn't load the heart-rate curve. Open this again when you're online.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let zones = activity.zones { PulseZoneBar(seconds: zones.map { $0 ?? 0 }) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: workout.id) { await load() }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        guard model.isConnected, let session = workout.pulseSession else { return }
        await model.load()
        // Neighbours matter: a recording closer to another workout belongs to that one.
        let from = workout.startedAt.addingTimeInterval(-86_400), to = workout.startedAt.addingTimeInterval(86_400)
        let nearby = try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.startedAt > from && $0.startedAt < to }))
        let activities = model.archive.activities.values.filter { $0.start > from && $0.start < to }
        activity = PulseMatcher.match((nearby ?? [workout]).compactMap(\.pulseSession), activities)[session.id]
        guard let activity else { return }
        do {
            samples = try await model.heartRate(during: activity)
        } catch {
            failed = !(error is CancellationError)
        }
    }
}
