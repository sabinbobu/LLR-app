import Charts
import SwiftUI

extension Theme {
    // Sleep depth is ordered, so one hue from dark to light rather than unrelated colours.
    static let sleepDeep = Color(red: 0.090, green: 0.341, blue: 0.675)
    static let sleepRem = Color(red: 0.200, green: 0.549, blue: 0.929)
    static let sleepLight = Color(red: 0.518, green: 0.725, blue: 0.953)
}

extension View {
    /// `bars` puts each weekday under the middle of its bar; lines sit on the day itself.
    func pulseAxes(_ range: PulseRange, bars: Bool = false) -> some View {
        // Labels start at their date, so one this close to the end would be cut off by the plot's edge.
        let lastLabel = Date.now.addingTimeInterval(-0.15 * Double(range.days) * 86_400)
        return chartXAxis {
            AxisMarks(values: .automatic(desiredCount: range == .week ? 7 : 4)) { value in
                if range == .week {
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: bars)
                } else if let date = value.as(Date.self), date <= lastLabel {
                    AxisValueLabel(format: range == .year ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated))
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                AxisValueLabel()
            }
        }
        .frame(height: 220)
        // Bigger axis labels collide; the readout above the chart gives the values at full size.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

extension Collection where Element: Identifiable, Element.ID == Int {
    /// The mark under the finger. Touches land between marks, so nearest wins.
    func nearest(to date: Date?) -> Element? {
        guard let date else { return nil }
        let day = PulseDate.day(of: date)
        return self.min { abs($0.id - day) < abs($1.id - day) }
    }
}
