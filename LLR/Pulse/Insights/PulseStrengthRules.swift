import Foundation

extension PulseRules {
    /// Last week's count only means something once there is a habit to compare with.
    private static func trainsRegularly(_ f: PulseFacts) -> Bool {
        f.strengthDays.contains { $0 <= f.today - PulseBaselines.minimumDays }
    }

    static func strengthFrequency(_ f: PulseFacts) -> PulseInsight? {
        let count = f.strengthDays.filter(f.lastWeek.contains).count
        guard trainsRegularly(f), count < 2 else { return nil }
        return PulseInsight(
            id: "strength.frequency", severity: .nudge, title: "Fewer than two strength days last week",
            body: "Two strength days a week is the WHO minimum. Short sessions count.",
            evidence: [.init(label: "Last week", value: count == 1 ? "1 session" : "\(count) sessions")], source: .who)
    }

    static func strengthVolume(_ f: PulseFacts) -> PulseInsight? {
        guard trainsRegularly(f) else { return nil }
        func week(_ back: Int) -> [MuscleGroup.RadarAxis: Double] {
            WeeklyVolume.sets(f.sets, week: PulseDate.date(f.lastWeek.lowerBound - 7 * back + 3), calendar: mondayWeeks)
        }
        // Only muscles you have trained lately: leaving one out entirely is a choice, not a lag.
        let trained = Set((1...4).flatMap { week($0).filter { $0.value >= 1 }.keys })
        let last = week(0), target = WeeklyVolume.targetRange.lowerBound
        let lagging = trained.map { (axis: $0, sets: last[$0] ?? 0) }.filter { $0.sets < target }
            .sorted { ($0.sets, $0.axis.rawValue) < ($1.sets, $1.axis.rawValue) }
        guard let lowest = lagging.first else { return nil }
        return PulseInsight(
            id: "strength.volume", severity: .info, title: "\(lowest.axis.rawValue) got the least work last week",
            body: "About 10 hard sets a week per muscle is a good target for growth. Add a few where you are furthest below.",
            evidence: lagging.prefix(3).map { .init(label: $0.axis.rawValue, value: "\($0.sets.formatted(.number.precision(.fractionLength(0...1)))) of 10 sets") },
            source: .volume)
    }

    static func plateau(_ f: PulseFacts) -> PulseInsight? {
        for lift in mainLifts(f) {
            guard Set(lift.points.map { PulseDate.monday(of: $0.day) }).count >= 8, let last = lift.points.last, last.day >= f.today - 14,
                  let best = bests(lift).last, f.today - best.day >= 42 else { continue }
            return PulseInsight(
                id: "strength.plateau", severity: .info, title: "\(lift.name) has stalled",
                body: "You train it regularly, but the estimated 1RM hasn't moved. Change the rep range or the variation for a few weeks.",
                evidence: [.init(label: "Since your best", value: "\((f.today - best.day) / 7) weeks"), .init(label: "Best estimate", value: weight(best.kg, f))],
                source: .progression, isRuleOfThumb: true)
        }
        return nil
    }

    static func record(_ f: PulseFacts) -> PulseInsight? {
        for lift in mainLifts(f) {
            let bests = bests(lift)
            guard bests.count >= 2, let newest = bests.last, newest.day >= f.today - 6 else { continue }
            return PulseInsight(
                id: "win.record", severity: .info, title: "New best on \(lift.name)",
                body: "Your highest estimated 1RM so far.",
                evidence: [.init(label: "Now", value: weight(newest.kg, f)), .init(label: "Before", value: weight(bests[bests.count - 2].kg, f))])
        }
        return nil
    }

    static func streak(_ f: PulseFacts) -> PulseInsight? {
        var weeks = 0, week = f.lastWeek
        while f.strengthDays.filter(week.contains).count >= 2 {
            weeks += 1
            week = week.lowerBound - 7...week.upperBound - 7
        }
        guard weeks >= 4 else { return nil }
        return PulseInsight(
            id: "win.streak", severity: .info, title: "\(weeks) weeks of steady lifting",
            body: "At least two strength sessions every week. Consistency is what drives progress.",
            evidence: [.init(label: "In a row", value: "\(weeks) weeks")])
    }

    private static func weight(_ kg: Double, _ f: PulseFacts) -> String { "\(f.unit.format(kg: kg)) \(f.unit.rawValue)" }

    private static func mainLifts(_ f: PulseFacts) -> [PulseFacts.Lift] {
        Array(f.lifts.filter { $0.recentSets > 0 }.sorted { ($1.recentSets, $0.name) < ($0.recentSets, $1.name) }.prefix(3))
    }

    /// Each point that beat everything before it.
    private static func bests(_ lift: PulseFacts.Lift) -> [(day: Int, kg: Double)] {
        lift.points.reduce(into: []) { if $1.kg > ($0.last?.kg ?? 0) { $0.append($1) } }
    }

    // Pulse's weeks start on Monday whatever the phone's region says.
    private static let mondayWeeks: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar
    }()
}
