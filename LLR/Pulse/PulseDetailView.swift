import SwiftUI

struct PulseDetailView: View {
    let kind: PulseSummary.Kind
    var model = PulseModel.shared
    @State private var range: PulseRange = .month
    @State private var selection: Date?

    var body: some View {
        let points = PulseTrend.points(kind, archive: model.archive, metrics: model.metrics, today: model.today, range: range)
        let nights = kind == .sleep ? PulseTrend.sleep(model.archive, today: model.today, range: range) : []
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("Range", selection: $range) {
                    ForEach(PulseRange.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 16) {
                    PulseReadout(kind: kind, point: selected(points), night: selected(nights), range: range)
                    switch kind {
                    case .hrv: PulseLevelChart(points: points, range: range, unit: "ms", selection: $selection)
                    case .restingHr: PulseLevelChart(points: points, range: range, unit: "bpm", selection: $selection)
                    case .sleep: PulseSleepChart(points: nights, range: range, selection: $selection)
                    case .load: PulseSessionLoadChart(points: points, range: range, selection: $selection)
                    }
                }
                .surfaceCard()
                if kind == .load {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Recent against long-term").font(.headline)
                        PulseFitnessChart(points: points, range: range, selection: $selection)
                    }
                    .surfaceCard()
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("How to read this").font(.headline)
                    Text(kind.explanation).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard()
            }
            .padding()
            .padding(.bottom, 40)
        }
        .background(Theme.background)
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selected(points)?.day)
        .onChange(of: range) { selection = nil }
    }

    /// The touched mark, or the newest one that has a value.
    private func selected(_ points: [PulseTrendPoint]) -> PulseTrendPoint? {
        points.nearest(to: selection) ?? points.last { $0.value != nil }
    }

    private func selected(_ nights: [PulseSleepPoint]) -> PulseSleepPoint? {
        nights.nearest(to: selection) ?? nights.last { $0.minutes != nil }
    }
}

extension PulseSummary.Kind {
    var title: String {
        switch self {
        case .hrv: "HRV"
        case .restingHr: "Resting HR"
        case .sleep: "Sleep"
        case .load: "Load"
        }
    }

    var explanation: String {
        switch self {
        case .hrv: "Dots are single nights and swing a lot. Read the line, your 7-day average, against the shaded band: your usual range over the 60 nights before. A line below the band for several days often means you are still recovering."
        case .restingHr: "Dots are single days, the line is your 7-day average and the dashed line your usual over the month before. A rise of 5 bpm or more can follow hard training, poor sleep, alcohol or illness."
        case .sleep: "Each bar is one night, split by the stages your watch estimated. The dashed line is 7 hours, the least recommended for adults. Trust the total more than the stages: watches measure stages roughly."
        case .load: "Load is session minutes weighted by how hard your heart worked. Lifting reads low because heart rate misses most of its strain. The lines compare your last 7 days with your last 42; a big jump above is a reason to hold volume, not a prediction of injury."
        }
    }
}
