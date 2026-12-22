import SwiftData
import SwiftUI

struct MainTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab
    @State private var presenter = ActiveWorkoutPresenter()
    @State private var barHeight: CGFloat = 0
    // Section-agnostic like the Workout tab: one workout at a time, gym or Kineto.
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var unfinished: [Workout]

    /// The app always opens on Home; the layout test opens each tab in turn.
    init(tab: AppTab = .home) {
        _tab = State(initialValue: tab)
    }

    var body: some View {
        Group {
            switch tab {
            case .home: HomeView()
            case .workout: WorkoutTabView()
            case .pulse: PulseView()
            case .fuel: FuelView()
            case .profile: ProfileView()
            }
        }
        // The bars float over every tab screen and the screens pushed from it, so their scroll
        // content gets the bars' real height to scroll its last row clear, mini bar included.
        .contentMargins(.bottom, barHeight + 8, for: .scrollContent)
        .environment(\.tabBarHeight, barHeight)
        // An overlay, not a safe-area inset: an inset doesn't reliably reach the scroll views inside
        // a NavigationStack, and where it did, the margin above would count the bars twice.
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let current = unfinished.first, presenter.presented == nil {
                    MiniWorkoutBar(workout: current, timer: .shared) { presenter.present(current) }
                }
                FloatingTabBar(selection: $tab)
            }
            // Can't loop: the bars' height never depends on the margin it sets.
            .background {
                GeometryReader { geo in
                    Color.clear.onChange(of: geo.size.height, initial: true) { _, height in barHeight = height }
                }
            }
        }
        .fullScreenCover(item: $presenter.presented, onDismiss: presenter.coverDismissed) { workout in
            ActiveWorkoutView(workout: workout) { presenter.pendingSummary = $0 }
        }
        .sheet(item: $presenter.summary, onDismiss: presenter.summaryDismissed) { WorkoutSummaryView(workout: $0) }
        // Catches anything Finish's own sync could have missed (e.g. a Lock Screen set logged
        // right before backgrounding) so the widget is never more than one background away from fresh.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                TrainingSnapshotSync.sync(context: context)
                PulseBackground.schedule()
            }
        }
        // Outermost, so the workout cover and the summary sheet see it too: presented content
        // inherits only what is set outside the modifier that presents it. The summary reads it
        // for the cooldown offer, and crashed on every Finish while this sat inside.
        .environment(presenter)
    }
}
