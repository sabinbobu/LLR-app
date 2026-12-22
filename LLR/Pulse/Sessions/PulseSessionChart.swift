import Charts
import SwiftUI

/// Heart rate over the session, with a tick under the curve for each completed set.
struct PulseSessionChart: View {
    let samples: [PulseHeartSample]
    let sets: [Date]

    var body: some View {
        let low = Double(samples.map(\.bpm).min() ?? 60) - 10
        let end = samples.last?.time ?? .now
        let lastLabel = end.addingTimeInterval(-0.15 * end.timeIntervalSince(samples.first?.time ?? end))
        VStack(alignment: .leading, spacing: 6) {
            Chart {
                ForEach(Array(zip(samples, PulseHeartSample.runs(samples))), id: \.0.time) { sample, run in
                    LineMark(x: .value("Time", sample.time), y: .value("Heart rate", sample.bpm), series: .value("Line", "\(run)"))
                        .foregroundStyle(Theme.accent)
                        .interpolationMethod(.monotone)
                }
                ForEach(sets, id: \.self) { set in
                    RuleMark(x: .value("Time", set), yStart: .value("Heart rate", low), yEnd: .value("Heart rate", low + 6))
                        .foregroundStyle(Color.primary.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }
            .chartYScale(domain: low...(Double(samples.map(\.bpm).max() ?? 180) + 5))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    // A label starts at its time, so one near the end would be cut off.
                    if let time = value.as(Date.self), time <= lastLabel {
                        AxisValueLabel(format: .dateTime.hour().minute())
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    AxisValueLabel()
                }
            }
            .frame(height: 150)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            if !sets.isEmpty {
                Text("Each tick is a completed set").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Time in heart-rate zones 1–5: one hue, stronger for harder, with the minutes written out.
struct PulseZoneBar: View {
    let seconds: [Double]

    var body: some View {
        let total = seconds.reduce(0, +)
        if total > 0 {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { proxy in
                    HStack(spacing: 2) {
                        ForEach(Array(seconds.enumerated()), id: \.offset) { index, value in
                            if value > 0 {
                                Theme.accent.opacity(0.2 + 0.2 * Double(index))
                                    .frame(width: max(2, (proxy.size.width - 8) * value / total))
                            }
                        }
                    }
                }
                .frame(height: 12)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(seconds.enumerated().filter { $0.element >= 30 }
                    .map { "Zone \($0.offset + 1): \(Int(($0.element / 60).rounded())) min" }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
