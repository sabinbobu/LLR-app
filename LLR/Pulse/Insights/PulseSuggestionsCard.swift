import SwiftData
import SwiftUI

struct PulseSuggestionsCard: View {
    let model: PulseModel
    @Query private var workouts: [Workout]
    @AppStorage(StorageKey.weightUnit) private var unit: WeightUnit = .kg
    @State private var showingAll = false

    init(model: PulseModel) {
        self.model = model
        // 400 days, as far back as Garmin-mcp's rules look.
        let cutoff = PulseDate.date(model.today - 400)
        _workouts = Query(filter: #Predicate<Workout> { $0.startedAt >= cutoff && $0.endedAt != nil }, sort: \.startedAt)
    }

    var body: some View {
        let insights = PulseRules.evaluate(PulseFacts(archive: model.archive, metrics: model.metrics, today: model.today, workouts: workouts, unit: unit))
        VStack(alignment: .leading, spacing: 16) {
            Text("Suggestions").font(.headline)
            if insights.isEmpty {
                Text("Nothing needs changing right now.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(showingAll ? insights : Array(insights.prefix(3))) { insight in
                if insight.id != insights.first?.id { Divider() }
                PulseInsightRow(insight: insight)
            }
            if insights.count > 3 {
                Button(showingAll ? "Show fewer" : "Show all \(insights.count)") { withAnimation { showingAll.toggle() } }
                    .buttonStyle(.quietRole)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
    }
}

struct PulseInsightRow: View {
    let insight: PulseInsight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(insight.title).font(.subheadline.weight(.semibold))
            } icon: {
                Image(systemName: insight.severity == .caution ? "exclamationmark.circle.fill" : insight.severity == .nudge ? "arrow.up.right.circle.fill" : "info.circle")
                    .foregroundStyle(insight.severity == .caution ? Color.orange : Theme.accent)
                    .accessibilityHidden(true)
            }
            Text(insight.body).font(.subheadline).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(insight.evidence, id: \.label) { item in
                    Text("\(item.label): \(Text(item.value).foregroundStyle(.primary).monospacedDigit())")
                }
            }
            .font(.footnote).foregroundStyle(.secondary)
            if let source = insight.source {
                Link(destination: source.url) {
                    Text(insight.isRuleOfThumb ? "Based on \(source.title); the threshold is a rule of thumb" : "Source: \(source.title)")
                        .font(.caption).multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
