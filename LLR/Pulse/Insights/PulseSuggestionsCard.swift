import SwiftData
import SwiftUI

struct PulseSuggestionsCard: View {
    let model: PulseModel
    @Query private var workouts: [Workout]
    @AppStorage(StorageKey.weightUnit) private var unit: WeightUnit = .kg
    @AppStorage(StorageKey.pulseAI) private var aiEnabled = false
    @AppStorage(StorageKey.fuelModel) private var aiModel = OpenRouterClient.defaultModel
    @State private var advisor = PulseAdviceModel()
    @State private var showingAll = false
    /// Kept because computing it reads every logged set, and a sync redraws this card up to 135 times.
    /// nil until the rules have run: before that, finding nothing means nothing.
    @State private var result: (found: [PulseInsight], ifNone: String)?

    init(model: PulseModel) {
        self.model = model
        // All of them: "your highest so far" is only true against every session.
        _workouts = Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \.startedAt)
    }

    var body: some View {
        let found = result?.found ?? []
        let advice = aiEnabled ? advisor.advice(for: found) : nil
        let insights = advice.map { PulseAdvisor.apply($0, to: found) } ?? found
        VStack(alignment: .leading, spacing: 16) {
            Text("Suggestions").font(.headline)
            if let overview = advice?.overview { Text(overview).font(.subheadline) }
            if aiEnabled, let problem = advisor.problem { Text(problem).font(.footnote).foregroundStyle(.secondary) }
            if insights.isEmpty, let result {
                Text(result.ifNone).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(showingAll ? insights : Array(insights.prefix(3))) { insight in
                if insight.id != insights.first?.id { Divider() }
                PulseInsightRow(insight: insight)
            }
            if insights.count > 3 {
                Button(showingAll ? "Show fewer" : "Show all \(insights.count)") { withAnimation { showingAll.toggle() } }
                    .buttonStyle(.quietRole)
            }
            if aiEnabled, found.contains(where: { $0.severity != .caution }) {
                if advice != nil {
                    Text("Worded by AI, except warnings. The findings and numbers come from your data.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Button(advisor.isAsking ? "Rewording…" : "Reword with AI") {
                        let week = PulseAdvisor.week(model.archive, model.metrics, today: model.today)
                        Task { await advisor.request(found, week: week, model: aiModel) }
                    }
                    .buttonStyle(.secondaryRole)
                    .disabled(advisor.isAsking)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
        .task(id: PulseFacts.fingerprint(archive: model.archive, today: model.today, isSyncing: model.progress != nil, workouts: workouts, unit: unit)) {
            evaluate()
        }
    }

    private func evaluate() {
        // The sync's end runs this again, so halfway through one only a first result is worth computing.
        guard result == nil || model.progress == nil else { return }
        let facts = PulseFacts(archive: model.archive, metrics: model.metrics, today: model.today, workouts: workouts, unit: unit)
        result = (PulseRules.evaluate(facts), PulseSummary.noSuggestions(model.archive))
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
