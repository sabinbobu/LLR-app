import SwiftUI

struct GymExerciseFields: View {
    @Binding var draft: CustomExerciseDraft

    var body: some View {
        Section {
            Picker("Tracking", selection: $draft.tracking) {
                ForEach(TrackingType.allCases) { Text($0.title).tag($0) }
            }
            RestTimerPicker(selection: $draft.restSeconds)
            // A hold has no reps to climb; saving as Duration clears any range (`Exercise.setTracking`).
            if draft.tracking != .duration {
                Picker("Rep range", selection: $draft.repRange) {
                    Text("Off").tag(ClosedRange<Int>?.none)
                    ForEach(Progression.presets, id: \.self) { range in
                        Text("\(range.lowerBound)–\(range.upperBound) reps").tag(ClosedRange<Int>?.some(range))
                    }
                }
            }
        } footer: {
            if draft.tracking != .duration {
                Text("With a rep range set, the next session aims for one more rep, and adds weight once every set reached the top.")
            }
        }
    }
}
