import SwiftUI

/// The numbers behind the mark under your finger, so reading an exact value never needs a tooltip
/// hidden beneath it.
struct PulseReadout: View {
    let kind: PulseSummary.Kind
    let point: PulseTrendPoint?
    let night: PulseSleepPoint?
    let range: PulseRange

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(when).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.bold).monospacedDigit())
            Text(detail).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var when: String {
        guard let day = point?.day else { return "No data in this range" }
        let date = PulseDate.date(day).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return range.isWeekly ? "Week of \(date)" : date
    }

    private var value: String {
        guard let value = point?.value else { return "–" }
        return switch kind {
        case .hrv: "\(Int(value.rounded())) ms"
        case .restingHr: "\(Int(value.rounded())) bpm"
        case .sleep: PulseSummary.duration(value)
        case .load: value == 0 ? "No session" : "\(Int(value.rounded()))"
        }
    }

    private var detail: String {
        func whole(_ value: Double) -> String { "\(Int(value.rounded()))" }
        var parts: [String] = []
        switch kind {
        case .hrv:
            if let average = point?.average { parts.append("7-day average \(whole(average))") }
            if let low = point?.low, let high = point?.high { parts.append("usual \(whole(low))–\(whole(high))") }
        case .restingHr:
            if let average = point?.average { parts.append("7-day average \(whole(average))") }
            if let usual = point?.usual { parts.append("usual \(whole(usual))") }
        case .sleep:
            for (name, minutes) in [("Deep", night?.deep), ("REM", night?.rem), ("light", night?.light), ("awake", night?.awake)] {
                if let minutes { parts.append("\(name) \(PulseSummary.duration(minutes))") }
            }
        case .load:
            if let recent = point?.average { parts.append("7-day average \(whole(recent))") }
            if let base = point?.usual { parts.append("42-day \(whole(base))") }
        }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }
}
