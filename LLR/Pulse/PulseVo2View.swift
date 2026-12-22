import SwiftUI

struct PulseVo2View: View {
    let model: PulseModel
    @State private var selection: Date?

    var body: some View {
        let points = PulseTrend.vo2(model.archive, today: model.today)
        let selected = points.nearest(to: selection) ?? points.last
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selected.map { PulseTrend.when($0.day, range: .month, today: model.today) } ?? "No estimate in the last year")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text(selected?.text ?? "–").font(.title2.weight(.bold).monospacedDigit())
                    }
                    .accessibilityElement(children: .combine)
                    PulseVo2Chart(points: points, today: model.today, selection: $selection)
                }
                .surfaceCard()
                VStack(alignment: .leading, spacing: 8) {
                    Text("How to read this").font(.headline)
                    Text("VO2 max is the most oxygen your body can use at full effort, in millilitres per kilogram of body weight per minute. Your watch estimates it from pace and heart rate on outdoor runs and brisk walks. It is not a lab test, so read the direction over months, not single marks. Your watch may show it rounded.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard()
            }
            .padding()
            .padding(.bottom, 40)
        }
        .background(Theme.background)
        .navigationTitle("VO2 max")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selected?.day)
    }
}
