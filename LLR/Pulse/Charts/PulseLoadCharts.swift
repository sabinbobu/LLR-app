import Charts
import SwiftUI

struct PulseSessionLoadChart: View {
    let points: [PulseTrendPoint]
    let range: PulseRange
    @Binding var selection: Date?

    var body: some View {
        let selected = points.nearest(to: selection)
        Chart(points) { point in
            if let value = point.value {
                BarMark(x: .value("Date", PulseDate.date(point.day), unit: range.isWeekly ? .weekOfYear : .day),
                        y: .value("Load", value), width: .ratio(0.7))
                    .foregroundStyle(Theme.accent.opacity(selected == nil || selected?.day == point.day ? 1 : 0.4))
                    .cornerRadius(3)
            }
        }
        .chartXSelection(value: $selection)
        .pulseAxes(range, bars: true)
    }
}

/// Same unit, so both averages share one axis: the gap between them is the message.
struct PulseFitnessChart: View {
    let points: [PulseTrendPoint]
    let range: PulseRange
    @Binding var selection: Date?

    private static let recent = "Last 7 days", base = "Last 42 days"

    var body: some View {
        Chart {
            ForEach(points) { point in
                let date = PulseDate.date(point.day)
                if let base = point.usual {
                    LineMark(x: .value("Date", date), y: .value("Load", base), series: .value("Average", Self.base))
                        .foregroundStyle(by: .value("Average", Self.base))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                }
                if let recent = point.average {
                    LineMark(x: .value("Date", date), y: .value("Load", recent), series: .value("Average", Self.recent))
                        .foregroundStyle(by: .value("Average", Self.recent))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }
            if let selected = points.nearest(to: selection) {
                RuleMark(x: .value("Date", PulseDate.date(selected.day))).foregroundStyle(Color.secondary).lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartForegroundStyleScale([Self.recent: Theme.accent, Self.base: Color.secondary])
        .chartLegend(position: .bottom, alignment: .leading)
        .chartXSelection(value: $selection)
        .pulseAxes(range)
    }
}
