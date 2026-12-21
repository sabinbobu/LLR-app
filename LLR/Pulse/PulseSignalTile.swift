import Charts
import SwiftUI

struct PulseSignalTile: View {
    let signal: PulseSummary.Signal

    private var title: String {
        switch signal.kind {
        case .hrv: "HRV"
        case .restingHr: "Resting HR"
        case .sleep: "Sleep"
        case .load: "Load"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                PulseStateIcon(state: signal.state).font(.subheadline)
            }
            Text(signal.value ?? "–")
                .font(.title3.weight(.semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
            trend.frame(height: 32)
            Text(signal.detail).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
        .accessibilityElement(children: .combine)
    }

    // Load happens per day, so it is bars; the others are levels, so a line. A missing night breaks the line.
    private var trend: some View {
        Chart(Array(signal.trend.enumerated()), id: \.offset) { index, value in
            if let value {
                if signal.kind == .load {
                    BarMark(x: .value("Day", index), y: .value(title, value), width: 4)
                        .foregroundStyle(Theme.accent)
                } else {
                    LineMark(x: .value("Day", index), y: .value(title, value), series: .value("Run", run(before: index)))
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
        }
        .chartXScale(domain: -0.5...13.5)
        .chartYScale(domain: .automatic(includesZero: signal.kind == .load))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityHidden(true)
    }

    /// Days either side of a gap get different run numbers, which Charts draws as separate lines.
    private func run(before index: Int) -> Int { signal.trend[..<index].filter { $0 == nil }.count }
}
