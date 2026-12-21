import SwiftUI

struct PulseView: View {
    @Environment(\.scenePhase) private var scenePhase
    var model = PulseModel.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) { content }
                    .padding()
                    // The shared margin alone leaves the last card partly behind the tab bar.
                    .padding(.bottom, 40)
            }
            .background(Theme.background)
            .navigationTitle("Pulse")
            .toolbar {
                if model.isConnected {
                    NavigationLink { GarminConnectionView() } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Garmin settings")
                }
            }
            .refreshable { await model.refresh() }
            // On the root screen, not the stack, so coming back from Connect starts the first sync.
            .task(id: scenePhase) {
                if scenePhase == .active { await model.activate() }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if !model.isLoaded {
            ProgressView().frame(maxWidth: .infinity, minHeight: 300)
        } else if !model.isConnected {
            PulseConnectCard()
        } else {
            PulseSyncStatus(model: model)
            if !model.archive.isEmpty {
                PulseTodayView(summary: PulseSummary(archive: model.archive, metrics: model.metrics, today: model.today), model: model)
            }
        }
    }
}
