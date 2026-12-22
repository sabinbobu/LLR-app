import SwiftUI

struct ActiveWorkoutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(StorageKey.weightUnit) private var unit: WeightUnit = .kg
    @State private var model: ActiveWorkoutModel
    @State private var showingPicker = false
    @State private var confirmDiscard = false
    @State private var confirmingFinish = false
    @State private var showingKinetoCheckOut = false
    /// Gym only: called after Finish keeps the workout, so the caller can show the summary sheet
    /// once this cover has dismissed. Kineto keeps its own check-out flow instead.
    var onFinished: ((Workout) -> Void)?

    init(workout: Workout, onFinished: ((Workout) -> Void)? = nil) {
        _model = State(initialValue: ActiveWorkoutModel(workout: workout))
        self.onFinished = onFinished
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    stats
                    ForEach(model.workout.orderedExercises) { entry in
                        ExerciseLogCard(entry: entry, model: model, unit: unit)
                    }
                    Button {
                        showingPicker = true
                    } label: {
                        Label("Add Exercise", systemImage: "plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    notesField
                    Button("Discard Workout", role: .destructive) { confirmDiscard = true }
                        .padding(.bottom, 24)
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    if let removal = model.removal {
                        UndoToast(title: removal.title) { model.undoRemoval() }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if model.restTimer.isRunning {
                        RestTimerBar(timer: model.restTimer)
                    }
                }
            }
            // Long enough to notice a slip, short enough not to sit over the next set.
            .task(id: model.removal?.id) {
                guard let id = model.removal?.id else { return }
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled, model.removal?.id == id else { return }
                model.removal = nil
            }
            .overlay(alignment: .top) {
                if let event = model.recordEvent {
                    PRBanner(event: event)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .task(id: model.recordEvent?.id) {
                guard model.recordEvent != nil else { return }
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                model.recordEvent = nil
            }
            .animation(.snappy, value: model.restTimer.isRunning)
            .animation(.snappy, value: model.removal?.id)
            .animation(.bouncy, value: model.recordEvent)
            .onAppear { LiveWorkoutActivity.sync(startIfNeeded: true) }
            // Typed weight/reps change the Lock Screen target; leaving the app is when that matters.
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { LiveWorkoutActivity.sync() }
            }
            .sensoryFeedback(.success, trigger: model.restTimer.finishedCount)
            .navigationTitle("Log Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .sheet(isPresented: $showingPicker) {
                if model.workout.section == .kineto {
                    KinetoCatalogView(mode: .pick { exercise, level in model.add(exercise, level: level) })
                } else {
                    ExercisePickerView { $0.forEach(model.add) }
                }
            }
            .sheet(isPresented: $showingKinetoCheckOut) {
                PainCheckOutSheet(model: model) { dismiss() }
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) {
                    model.discard()
                    dismiss()
                }
            }
            // An alert, not a dialog: it always shows the way back as a button.
            .alert("Finish workout?", isPresented: $confirmingFinish) {
                Button("Finish", role: .destructive) { finishWorkout() }
                Button("Keep Training", role: .cancel) {}
            } message: {
                Text(FinishCheck(model.workout).warning ?? "")
            }
        }
    }

    private func finishWorkout() {
        let workout = model.workout
        if model.finish() { onFinished?(workout) }
        dismiss()
    }

    private var stats: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Duration").font(.caption).foregroundStyle(.secondary)
                Text(model.workout.startedAt, style: .timer)
                    .foregroundStyle(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Volume").font(.caption).foregroundStyle(.secondary)
                Text("\(unit.format(kg: model.workout.volumeKg)) \(unit.rawValue)")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Sets").font(.caption).foregroundStyle(.secondary)
                Text("\(model.workout.completedSets.count)")
            }
            // Kineto is back-care, not a lifting PR chase — the count would be noise, not motivation.
            if model.workout.section == .gym {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Records").font(.caption).foregroundStyle(.secondary)
                    Label("\(model.workout.recordSetCount)", systemImage: "trophy.fill")
                        .foregroundStyle(model.workout.recordSetCount > 0 ? .yellow : .secondary)
                }
            }
            Spacer(minLength: 0)
            if model.workout.section == .gym {
                Menu {
                    CategoryPicker(category: Binding(get: { model.workout.category }, set: { model.workout.category = $0 }))
                } label: {
                    if model.workout.category == .none {
                        Image(systemName: "tag")
                    } else {
                        CategoryChip(category: model.workout.category)
                    }
                }
                .accessibilityLabel("Session category")
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        // One row for five items: past this size the numbers get cut off, not bigger.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var notesField: some View {
        TextField("Add private notes", text: Binding(get: { model.workout.notes }, set: { model.workout.notes = $0 }), axis: .vertical)
            .lineLimit(1...4)
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            // Minimise, not cancel: the workout stays open and resumable from the Workout tab.
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Finish") {
                if model.workout.section == .kineto {
                    showingKinetoCheckOut = true
                } else if FinishCheck(model.workout).warning != nil {
                    confirmingFinish = true
                } else {
                    finishWorkout()
                }
            }
            .buttonStyle(.borderedProminent)
            // Discard is the deliberate way out of an empty workout. Kineto keeps Finish: a session
            // with pain recorded and nothing ticked is still saved.
            .disabled(model.workout.section == .gym && FinishCheck(model.workout) == .nothingLogged)
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
        }
    }
}
