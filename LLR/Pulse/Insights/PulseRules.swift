import Foundation

/// Garmin-mcp's rules, with strength read from the sets logged here instead of the watch's guesses.
/// Each returns nil when it has nothing to say, including when there is too little history.
enum PulseRules {
    static let all: [(PulseFacts) -> PulseInsight?] = [
        recoveryDip, sleepShort, sleepIrregular, loadSpike, intensityMinutes, steps, lateSession, steadierBedtime,
        strengthFrequency, strengthVolume, plateau, record, streak,
    ]

    /// Most important first.
    static func evaluate(_ facts: PulseFacts) -> [PulseInsight] {
        // Swift's sort isn't documented as stable, so ties fall back to the order above.
        all.compactMap { $0(facts) }.enumerated()
            .sorted { ($0.element.severity, $0.offset) < ($1.element.severity, $1.offset) }
            .map(\.element)
    }

    static func recoveryDip(_ f: PulseFacts) -> PulseInsight? {
        guard let row = f.row, let week = row.hrv.week, let low = row.hrv.low,
              let resting = row.restingHrWeek, let usual = row.restingHrBaseline,
              week < low, resting - usual >= PulseSummary.Limits.restingHrRise else { return nil }
        return PulseInsight(
            id: "recovery.dip", severity: .caution, title: "Your body is still recovering",
            body: "HRV is below your usual range while resting heart rate is up. Keep today easy or technical and look again tomorrow.",
            evidence: [.init(label: "7-day HRV", value: "\(whole(week)) ms, usual from \(whole(low))"),
                       .init(label: "Resting HR", value: "\(whole(resting)) bpm, usual \(whole(usual))")],
            source: .hrv, isRuleOfThumb: true)
    }

    static func sleepShort(_ f: PulseFacts) -> PulseInsight? {
        guard f.archive.nights.count >= PulseBaselines.minimumDays else { return nil }
        let week = f.nights(f.today - 6...f.today).compactMap(\.minutes)
        let short = week.filter { $0 < PulseSummary.Limits.shortNightMinutes }.count
        guard short >= PulseSummary.Limits.shortNights, let mean = PulseStats.mean(week) else { return nil }
        return PulseInsight(
            id: "sleep.short", severity: .nudge, title: "Short on sleep this week",
            body: "Adults do best on 7 hours or more. Move bedtime earlier rather than sleeping in.",
            evidence: [.init(label: "Under 7 h", value: "\(short) of \(week.count) nights"), .init(label: "Average", value: PulseSummary.duration(mean))],
            source: .sleepLength)
    }

    static func sleepIrregular(_ f: PulseFacts) -> PulseInsight? {
        let nights = timed(f.nights(f.today - 13...f.today))
        guard f.archive.nights.count >= PulseBaselines.minimumDays, nights.count >= 10,
              let bed = PulseSleep.spread(nights.map(\.bedtime)), let wake = PulseSleep.spread(nights.map(\.wake)),
              max(bed, wake) > 60 else { return nil }
        return PulseInsight(
            id: "sleep.irregular", severity: .nudge, title: "Your sleep times move around",
            body: "Regular sleep is linked with better health, separately from how long you sleep. Fix your wake time first, weekends included.",
            evidence: [.init(label: "Bedtime varies by", value: "±\(whole(bed)) min"), .init(label: "Wake time varies by", value: "±\(whole(wake)) min")],
            source: .sleepRegularity, isRuleOfThumb: true)
    }

    static func loadSpike(_ f: PulseFacts) -> PulseInsight? {
        guard let ratio = f.row?.load.ratio, ratio > PulseSummary.Limits.loadRatio else { return nil }
        return PulseInsight(
            id: "load.spike", severity: .nudge, title: "Training jumped this week",
            body: "This week is well above your last four. Hold volume where it is; this flags a trend, it does not predict injury.",
            evidence: [.init(label: "This week vs last four", value: "\(ratio.formatted(.number.precision(.fractionLength(2))))×")],
            source: .load)
    }

    static func intensityMinutes(_ f: PulseFacts) -> PulseInsight? {
        let history = f.archive.days.values.filter { $0.moderateMinutes != nil || $0.vigorousMinutes != nil }
        let known = history.filter { f.lastWeek.contains($0.day) }
        guard history.count >= PulseBaselines.minimumDays, known.count >= 5 else { return nil }
        // A vigorous minute counts double, as in the WHO guideline.
        let total = known.reduce(0) { $0 + ($1.moderateMinutes ?? 0) + 2 * ($1.vigorousMinutes ?? 0) }
        guard total < 150 else { return nil }
        return PulseInsight(
            id: "activity.minutes", severity: .nudge, title: "Light on cardio last week",
            body: "The WHO recommends at least 150 minutes a week. Brisk walks or a short finisher count.",
            evidence: [.init(label: "Last week", value: "\(total) of 150 min")], source: .who)
    }

    static func steps(_ f: PulseFacts) -> PulseInsight? {
        guard f.archive.days.values.filter({ $0.steps != nil }).count >= PulseBaselines.minimumDays,
              let steps = f.row?.stepsWeek, steps < 7000 else { return nil }
        return PulseInsight(
            id: "activity.steps", severity: .nudge, title: "Fewer steps than usual advice",
            body: "Health benefits keep rising up to about 7,000 steps a day. A daily walk closes most of the gap.",
            evidence: [.init(label: "7-day average", value: "\(Int(steps).formatted()) steps")], source: .steps)
    }

    static func lateSession(_ f: PulseFacts) -> PulseInsight? {
        guard let maxHr = f.metrics.maxHr, f.archive.nights.count >= PulseBaselines.minimumDays,
              let usual = PulseStats.median(f.archive.nights.values.compactMap(\.minutes)) else { return nil }
        for night in f.nights(f.today - 6...f.today).reversed() {
            guard let minutes = night.minutes, minutes < usual else { continue }
            let hard = f.archive.activities.values.contains {
                guard $0.seconds != nil, let average = $0.averageHr, Double(average) >= 0.77 * maxHr else { return false }
                return (0...3600).contains(night.start.timeIntervalSince($0.end))
            }
            guard hard else { continue }
            return PulseInsight(
                id: "sleep.late", severity: .info, title: "A hard session ended close to bedtime",
                body: "Vigorous exercise ending under an hour before bed can cut into sleep. Finish earlier if you see this repeat.",
                evidence: [.init(label: "That night", value: PulseSummary.duration(minutes)), .init(label: "Your usual", value: PulseSummary.duration(usual))],
                source: .lateExercise)
        }
        return nil
    }

    static func steadierBedtime(_ f: PulseFacts) -> PulseInsight? {
        let recent = timed(f.nights(f.today - 13...f.today)), before = timed(f.nights(f.today - 27...f.today - 14))
        guard recent.count >= 10, before.count >= 10, let now = PulseSleep.spread(recent.map(\.bedtime)),
              let then = PulseSleep.spread(before.map(\.bedtime)), then - now >= 15 else { return nil }
        return PulseInsight(
            id: "win.bedtime", severity: .info, title: "Your bedtime is getting steadier",
            body: "It moves around less than in the two weeks before. Keep it going.",
            evidence: [.init(label: "Now", value: "±\(whole(now)) min"), .init(label: "Before", value: "±\(whole(then)) min")])
    }

    static func whole(_ value: Double) -> String { "\(Int(value.rounded()))" }

    private static func timed(_ nights: [PulseNight]) -> [(bedtime: Double, wake: Double)] {
        nights.compactMap { night in night.bedtime.flatMap { bed in night.wake.map { (bed, $0) } } }
    }
}

extension PulseInsight.Source {
    private static func pubmed(_ title: String, _ path: String) -> Self { .init(title: title, url: URL(string: "https://" + path)!) }
    static let hrv = pubmed("AIS HRV guidelines, 2023", "www.ais.gov.au/__data/assets/pdf_file/0013/1130260/HRV-BPG_FINAL.pdf")
    static let sleepLength = pubmed("AASM/SRS consensus, SLEEP 2015", "pmc.ncbi.nlm.nih.gov/articles/PMC4434546/")
    static let sleepRegularity = pubmed("Windred et al., SLEEP 2024", "pmc.ncbi.nlm.nih.gov/articles/PMC10782501/")
    static let load = pubmed("Gabbett, BJSM 2016", "pmc.ncbi.nlm.nih.gov/articles/PMC4789704/")
    static let who = pubmed("WHO guidelines, BJSM 2020", "pmc.ncbi.nlm.nih.gov/articles/PMC7719906/")
    static let steps = pubmed("Ding et al., Lancet Public Health 2025", "pubmed.ncbi.nlm.nih.gov/40713949/")
    static let lateExercise = pubmed("Stutz et al., Sports Medicine 2019", "pubmed.ncbi.nlm.nih.gov/30374942/")
    static let volume = pubmed("ACSM position stand, 2026", "pmc.ncbi.nlm.nih.gov/articles/PMC12965823/")
    static let progression = pubmed("ACSM position stand, 2009", "pubmed.ncbi.nlm.nih.gov/19204579/")
}
