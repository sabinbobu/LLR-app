import SwiftUI

struct PulseTodayView: View {
    let summary: PulseSummary
    let model: PulseModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(summary.title).font(.title2.weight(.bold))
            } icon: {
                PulseStateIcon(state: summary.state).font(.title2)
            }
            Text(summary.detail).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
        .accessibilityElement(children: .combine)

        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(summary.signals) { signal in
                NavigationLink {
                    LazyDestination { PulseDetailView(kind: signal.kind, model: model) }
                } label: {
                    PulseSignalTile(signal: signal)
                }
                .buttonStyle(.plain)
            }
        }
        PulseVo2Card(model: model)
        PulseMuscleCard()
        PulseSuggestionsCard(model: model)
        PulseTrendCard(kind: .hrv, model: model)
        PulseTrendCard(kind: .sleep, model: model)
    }
}

/// Shape as well as colour, so the state never depends on telling green from orange.
struct PulseStateIcon: View {
    let state: PulseSummary.State

    var body: some View {
        switch state {
        case .good: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("In range")
        case .watch: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).accessibilityLabel("Worth watching")
        case .learning: Image(systemName: "circle.dotted").foregroundStyle(.secondary).accessibilityLabel("Not enough data")
        }
    }
}
