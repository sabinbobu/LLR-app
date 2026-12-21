import Charts
import SwiftUI

extension Theme {
    // Sleep depth is ordered, so one hue from dark to light rather than unrelated colours.
    static let sleepDeep = Color(red: 0.090, green: 0.341, blue: 0.675)
    static let sleepRem = Color(red: 0.200, green: 0.549, blue: 0.929)
    static let sleepLight = Color(red: 0.518, green: 0.725, blue: 0.953)
}

extension View {
    func pulseAxes(_ range: PulseRange) -> some View {
        chartXAxis {
            AxisMarks(values: .automatic(desiredCount: range == .week ? 7 : 4)) {
                AxisValueLabel(format: range == .week ? .dateTime.weekday(.narrow)
                               : range == .year ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated))
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                AxisValueLabel()
            }
        }
        .frame(height: 220)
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
