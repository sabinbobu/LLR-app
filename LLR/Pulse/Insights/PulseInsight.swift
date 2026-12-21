import Foundation

struct PulseInsight: Equatable, Identifiable {
    enum Severity: Int, Comparable {
        case caution, nudge, info
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    struct Evidence: Equatable {
        let label: String
        let value: String
    }

    struct Source: Equatable {
        let title: String
        let url: URL
    }

    let id: String
    let severity: Severity
    let title: String
    let body: String
    let evidence: [Evidence]
    /// The study the advice rests on; nil for plain facts such as a new record.
    var source: Source?
    /// The source backs the idea but the exact threshold is ours.
    var isRuleOfThumb = false
}

/// Everything the rules may look at, gathered once.
struct PulseFacts {
    struct Lift {
        let name: String
        /// Working sets with a load in the last 12 weeks, to pick the main lifts.
        let recentSets: Int
        /// Best estimated 1RM per session, oldest first.
        let points: [(day: Int, kg: Double)]
    }

    let today: Int
    let archive: PulseArchive
    let metrics: PulseMetrics
    /// Days with a strength session, one entry per session.
    var strengthDays: [Int] = []
    var sets: [MuscleRecovery.Entry] = []
    var lifts: [Lift] = []
    var unit: WeightUnit = .kg

    var row: PulseMetrics.Day? { metrics[today] }
    /// The last full Monday-to-Sunday week.
    var lastWeek: ClosedRange<Int> { let monday = PulseDate.monday(of: today); return monday - 7...monday - 1 }
    func nights(_ range: ClosedRange<Int>) -> [PulseNight] { range.compactMap { archive.nights[$0] } }
}
