import SwiftData
import SwiftUI

/// The half of recovery the watch can't see: which muscles LLR's own sets say are still tired.
struct PulseMuscleCard: View {
    @Query private var workouts: [Workout]

    init() {
        // Same reach as MuscleRecoveryInput: older sessions have fully cleared.
        let cutoff = Calendar.current.date(byAdding: .day, value: -4, to: .now) ?? .distantPast
        _workouts = Query(filter: #Predicate<Workout> { $0.startedAt >= cutoff }, sort: \.startedAt, order: .reverse)
    }

    var body: some View {
        let tired = MuscleRecoveryInput.statuses(for: workouts).values.filter { $0.percent < 80 }.sorted { $0.percent < $1.percent }
        NavigationLink {
            LazyDestination { MuscleRecoveryView(workouts: workouts) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Muscles").font(.headline)
                    Text(tired.isEmpty ? "All recovered from your logged sets"
                         : "Still recovering: " + tired.prefix(3).map { "\($0.muscle.rawValue) \(Int($0.percent))%" }.joined(separator: ", "))
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }
}
