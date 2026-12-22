import Charts
import SwiftUI

/// HRV and resting heart rate: each night as a dot, the 7-day average as the line, your usual
/// range behind it. The dots are noisy on purpose; the line is what to read.
struct PulseLevelChart: View {
    let points: [PulseTrendPoint]
    let range: PulseRange
    let unit: String
    @Binding var selection: Date?

    var body: some View {
        Chart {
            ForEach(points) { point in
                let date = PulseDate.date(point.day)
                if let low = point.low, let high = point.high {
                    AreaMark(x: .value("Date", date), yStart: .value("Usual low", low), yEnd: .value("Usual high", high),
                             series: .value("Band", "band\(point.bandRun)"))
                        .foregroundStyle(Theme.accent.opacity(0.12))
                }
                if let usual = point.usual {
                    LineMark(x: .value("Date", date), y: .value("Usual", usual), series: .value("Line", "usual\(point.usualRun)"))
                        .foregroundStyle(Color.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                if let value = point.value {
                    PointMark(x: .value("Date", date), y: .value(unit, value))
                        .foregroundStyle(Theme.accent.opacity(0.35))
                        .symbolSize(range == .quarter ? 14 : 28)
                }
                if let average = point.average {
                    LineMark(x: .value("Date", date), y: .value("7-day average", average), series: .value("Line", "average\(point.run)"))
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
            if let selected = points.nearest(to: selection) {
                RuleMark(x: .value("Date", PulseDate.date(selected.day)))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXSelection(value: $selection)
        .pulseAxes(range)
    }
}
