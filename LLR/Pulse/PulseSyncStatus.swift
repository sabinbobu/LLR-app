import SwiftUI

/// One line when all is well; a card only when there is something to wait for or do.
struct PulseSyncStatus: View {
    let model: PulseModel

    var body: some View {
        if let progress = model.progress {
            // Without a finished sync the baselines are still being filled in, so say what the wait is for.
            VStack(alignment: .leading, spacing: 8) {
                Text(model.archive.lastSync == nil ? "Fetching your history" : "Updating").font(.subheadline.weight(.semibold))
                ProgressView(value: progress)
                if model.archive.lastSync == nil {
                    Text("Up to two years, newest first. The first time takes a few minutes; you can leave and it continues when you return.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .surfaceCard()
        } else if let problem = model.problem {
            VStack(alignment: .leading, spacing: 12) {
                Label(problem, systemImage: "exclamationmark.triangle").font(.subheadline)
                Button("Try again") { Task { await model.refresh() } }.buttonStyle(.secondaryRole)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        } else if let synced = model.archive.lastSync {
            Text("Synced \(synced.formatted(.relative(presentation: .named)))")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
