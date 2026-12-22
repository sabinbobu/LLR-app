import Foundation

/// Today at a glance: four signals, each against your own normal, and a verdict that only counts
/// them. There is deliberately no blended score, because nothing would show where it came from.
struct PulseSummary: Equatable {
    enum State: Equatable { case good, watch, learning }
    enum Kind: String, CaseIterable { case hrv, restingHr, sleep, load }

    struct Signal: Equatable, Identifiable {
        let kind: Kind
        var value: String?
        var detail: String
        var state: State
        /// The last 14 days, oldest first; nil where the watch has nothing.
        var trend: [Double?]
        var id: Kind { kind }
    }

    enum Limits {
        static let restingHrRise = 5.0
        static let shortNightMinutes = 420.0
        static let shortNights = 3
        static let loadRatio = 1.3
    }

    var signals: [Signal]
    var state: State
    var title: String
    var detail: String

    init(archive: PulseArchive, metrics: PulseMetrics, today: Int) {
        let trendDays = (today - 13)...today
        let hrv = Self.hrv(archive, metrics, today, trendDays)
        let resting = Self.resting(archive, metrics, today, trendDays)
        let sleep = Self.sleep(archive, today, trendDays)
        let load = Self.load(metrics, today, trendDays)
        signals = [hrv, resting, sleep, load]

        let watched = signals.filter { $0.state == .watch }
        let good = signals.filter { $0.state == .good }
        let recorded = Self.recordedDays(archive)
        let hasHistory = recorded.count >= PulseBaselines.minimumDays
        if let newest = recorded.max(), newest < today - 1 {
            state = .learning
            title = "No recent data"
            detail = "Your last night on record is \(PulseDate.date(newest).formatted(.dateTime.day().month(.wide))). Wear the watch overnight and sync it with Garmin Connect."
        } else if hasHistory, watched.count >= 2 {
            state = .watch
            title = "Take it easier today"
            detail = watched.map { Self.reason($0.kind) }.joined(separator: " ")
        } else if hasHistory, let one = watched.first {
            state = .watch
            title = "One thing to watch"
            detail = Self.reason(one.kind)
        } else if hrv.state == .good || resting.state == .good {
            state = .good
            title = "Good to train"
            detail = "No warning signs in your " + good.map { Self.name($0.kind) }.formatted(.list(type: .and)) + "."
        } else if hasHistory, hrv.value == nil, resting.value == nil {
            // Neither average exists below 4 readings in 7 days, however long the history is.
            state = .learning
            title = "Not enough nights this week"
            detail = "Recovery compares your last 7 days with your usual. Wear the watch on at least 4 nights."
        } else {
            state = .learning
            title = "Learning your normal"
            detail = "Recovery needs \(PulseBaselines.minimumDays) nights with the watch to know what is usual for you."
        }
    }

    /// A row can exist without a measurement; only days with one count as history.
    static func recordedDays(_ archive: PulseArchive) -> Set<Int> {
        Set(archive.days.filter { $0.value.restingHr != nil }.keys)
            .union(archive.nights.filter { $0.value.minutes != nil }.keys)
            .union(archive.hrv.filter { $0.value.lastNight != nil }.keys)
    }

    /// For the suggestions card when no rule fired. The rules stay silent on thin data, which is no all-clear.
    static func noSuggestions(_ archive: PulseArchive) -> String {
        recordedDays(archive).count < PulseBaselines.minimumDays
            ? "Suggestions start after \(PulseBaselines.minimumDays) nights with the watch." : "Nothing needs changing right now."
    }

    static func name(_ kind: Kind) -> String {
        switch kind {
        case .hrv: "HRV"
        case .restingHr: "resting heart rate"
        case .sleep: "sleep"
        case .load: "training load"
        }
    }

    private static func reason(_ kind: Kind) -> String {
        switch kind {
        case .hrv: "Your 7-day HRV is below your usual range."
        case .restingHr: "Your resting heart rate is up on last month."
        case .sleep: "Several nights this week were under 7 hours."
        case .load: "This week's training is well above your last four."
        }
    }

    private static func hrv(_ archive: PulseArchive, _ metrics: PulseMetrics, _ today: Int, _ range: ClosedRange<Int>) -> Signal {
        let now = metrics[today]?.hrv
        var signal = Signal(kind: .hrv, value: now?.week.map { "\(Int($0.rounded())) ms" }, detail: "", state: .learning,
                            trend: range.map { archive.hrv[$0]?.lastNight })
        if let low = now?.low, let high = now?.high {
            signal.detail = "Usual \(Int(low.rounded()))–\(Int(high.rounded())) ms"
            if let week = now?.week { signal.state = week < low ? .watch : .good }
        } else {
            let nights = (today - 60..<today).filter { archive.hrv[$0]?.lastNight != nil }.count
            signal.detail = "\(nights) of \(PulseBaselines.minimumDays) nights"
        }
        return signal
    }

    private static func resting(_ archive: PulseArchive, _ metrics: PulseMetrics, _ today: Int, _ range: ClosedRange<Int>) -> Signal {
        let now = metrics[today]
        var signal = Signal(kind: .restingHr, value: now?.restingHrWeek.map { "\(Int($0.rounded())) bpm" }, detail: "Learning your usual",
                            state: .learning, trend: range.map { archive.days[$0]?.restingHr.map(Double.init) })
        if let baseline = now?.restingHrBaseline {
            signal.detail = "Usual \(Int(baseline.rounded())) bpm"
            if let week = now?.restingHrWeek { signal.state = week - baseline >= Limits.restingHrRise ? .watch : .good }
        }
        return signal
    }

    private static func sleep(_ archive: PulseArchive, _ today: Int, _ range: ClosedRange<Int>) -> Signal {
        let week = (today - 6...today).compactMap { archive.nights[$0]?.minutes }
        let short = week.filter { $0 < Limits.shortNightMinutes }.count
        var signal = Signal(kind: .sleep, value: PulseStats.mean(week).map(duration), detail: "No nights this week", state: .learning,
                            trend: range.map { archive.nights[$0]?.minutes })
        guard !week.isEmpty else { return signal }
        signal.state = short >= Limits.shortNights ? .watch : .good
        signal.detail = short == 0 ? "No night under 7 h" : "\(short) of \(week.count) nights under 7 h"
        return signal
    }

    private static func load(_ metrics: PulseMetrics, _ today: Int, _ range: ClosedRange<Int>) -> Signal {
        let now = metrics[today]?.load
        var signal = Signal(kind: .load, value: now?.ratio.map { "\($0.formatted(.number.precision(.fractionLength(2))))×" },
                            detail: "This week vs last four", state: .learning, trend: range.map { metrics[$0]?.load.load })
        if let ratio = now?.ratio {
            signal.state = ratio > Limits.loadRatio ? .watch : .good
        } else {
            signal.detail = metrics.days.count < 28 ? "\(metrics.days.count) of 28 days" : "No sessions with heart rate"
        }
        return signal
    }

    static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return total < 60 ? "\(total) min" : "\(total / 60) h \(total % 60) min"
    }
}
