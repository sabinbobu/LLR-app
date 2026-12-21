import SwiftUI

/// A month at a glance on the tab; tapping opens the full chart with ranges and scrubbing.
struct PulseTrendCard: View {
    let kind: PulseSummary.Kind
    let model: PulseModel

    var body: some View {
        NavigationLink {
            LazyDestination { PulseDetailView(kind: kind, model: model) }
        } label: {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("\(kind.title), last 30 days").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                Group {
                    if kind == .sleep {
                        PulseSleepChart(points: PulseTrend.sleep(model.archive, today: model.today, range: .month), range: .month, selection: .constant(nil))
                    } else {
                        PulseLevelChart(points: PulseTrend.points(kind, archive: model.archive, metrics: model.metrics, today: model.today, range: .month),
                                        range: .month, unit: kind.title, selection: .constant(nil))
                    }
                }
                // Otherwise the chart takes the touch and the card neither opens nor scrolls.
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }
}
