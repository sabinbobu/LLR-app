import Charts
import SwiftUI

struct PulseSleepChart: View {
    let points: [PulseSleepPoint]
    let range: PulseRange
    @Binding var selection: Date?

    var body: some View {
        Chart {
            ForEach(points) { point in
                // Deepest at the bottom, where bars are easiest to compare.
                ForEach([("Deep", point.deep), ("REM", point.rem), ("Light", point.light)], id: \.0) { stage, minutes in
                    if let minutes {
                        BarMark(x: .value("Night", PulseDate.date(point.day), unit: range.isWeekly ? .weekOfYear : .day),
                                y: .value("Hours", minutes / 60), width: .ratio(0.7))
                            .foregroundStyle(by: .value("Stage", stage))
                            .opacity(selected == nil || selected?.day == point.day ? 1 : 0.4)
                    }
                }
            }
            RuleMark(y: .value("Seven hours", PulseSummary.Limits.shortNightMinutes / 60))
                .foregroundStyle(Color.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .chartForegroundStyleScale(["Deep": Theme.sleepDeep, "REM": Theme.sleepRem, "Light": Theme.sleepLight])
        .chartLegend(position: .bottom, alignment: .leading)
        .chartXSelection(value: $selection)
        .pulseAxes(range, bars: true)
    }

    private var selected: PulseSleepPoint? { points.nearest(to: selection) }
}
