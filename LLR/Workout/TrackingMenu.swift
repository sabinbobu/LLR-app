import SwiftUI

/// What this exercise's sets record. Remembered per exercise, so a push-up or plank is set once
/// and every later session opens that way.
struct TrackingMenu: View {
    let entry: WorkoutExercise
    let model: ActiveWorkoutModel

    var body: some View {
        let current = entry.tracking
        Menu {
            Picker("Tracking", selection: Binding(get: { current }, set: { model.setTracking($0, for: entry) })) {
                ForEach(TrackingType.allCases) { Label($0.title, systemImage: $0.systemImage).tag($0) }
            }
        } label: {
            Label("Tracking: \(current.title)", systemImage: current.systemImage)
                .foregroundStyle(Theme.accent)
        }
    }
}
