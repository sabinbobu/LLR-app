import SwiftUI

/// Fitness moves over months, so it sits below the four daily signals and never counts in the verdict.
struct PulseVo2Card: View {
    let model: PulseModel

    var body: some View {
        // Gone rather than empty: without outdoor runs or walks there may never be an estimate.
        if let latest = PulseTrend.vo2(model.archive, today: model.today).last {
            NavigationLink {
                LazyDestination { PulseVo2View(model: model) }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("VO2 max").font(.headline)
                        Text("Estimated \(PulseDate.date(latest.day).formatted(.dateTime.day().month(.abbreviated)))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(latest.text).font(.title3.weight(.semibold).monospacedDigit())
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .surfaceCard()
            }
            .buttonStyle(.plain)
        }
    }
}
