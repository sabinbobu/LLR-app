import Charts
import SwiftUI

/// A year of VO2 max. The line runs on between marks, unlike the nightly charts: an estimate stands until the next.
struct PulseVo2Chart: View {
    let points: [PulseVo2]
    let today: Int
    @Binding var selection: Date?

    var body: some View {
        Chart {
            ForEach(points) { point in
                let date = PulseDate.date(point.day)
                LineMark(x: .value("Date", date), y: .value("VO2 max", point.value))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                PointMark(x: .value("Date", date), y: .value("VO2 max", point.value))
                    .foregroundStyle(Theme.accent)
                    .symbolSize(20)
            }
            if let selected = points.nearest(to: selection) {
                RuleMark(x: .value("Date", PulseDate.date(selected.day)))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        // The whole year even when estimates stopped months ago, so an old one looks old.
        .chartXScale(domain: PulseDate.date(today - PulseRange.year.days)...PulseDate.date(today))
        .chartYScale(domain: scale)
        .chartXSelection(value: $selection)
        .pulseAxes(.year)
    }

    /// Two points of room either side, so a change of a few tenths doesn't look like a cliff.
    private var scale: ClosedRange<Double> {
        let values = points.map(\.value)
        return ((values.min() ?? 40) - 2).rounded(.down)...((values.max() ?? 50) + 2).rounded(.up)
    }
}
