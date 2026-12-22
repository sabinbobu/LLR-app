import SwiftData
import SwiftUI
import UIKit
import XCTest
@testable import LLR

/// Hosts the real tab view on the simulator: the bars only float over a tab's scroll view, so
/// nothing but laid-out insets shows whether its last row can still be scrolled into the open.
@MainActor
final class TabBarLayoutTests: XCTestCase {
    /// Kept until the run ends: a closed screen's queries can outlive it, and another test's save
    /// would crash them if their store were gone.
    private static var containers: [ModelContainer] = []

    func testEveryTabScrollsItsLastRowClearOfTheBars() throws {
        for tab in AppTab.allCases {
            let container = try ModelContainer(
                for: Exercise.self, Workout.self, WorkoutExercise.self, SetEntry.self,
                Routine.self, RoutineExercise.self, RoutineSetPlan.self,
                BodyMeasurement.self, ProgressPhoto.self, FoodEntry.self, ExerciseMedia.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
            Self.containers.append(container)
            let screen = try HostedScreen(MainTabView(tab: tab).tint(Theme.accent).modelContainer(container))
            defer { screen.close() }

            let tabBar = height(of: FloatingTabBar(selection: .constant(tab)))
            assertClear(screen, bars: tabBar, "\(tab.title) tab, no workout")

            let workout = Workout()
            container.mainContext.insert(workout)
            try container.mainContext.save()
            let miniBar = height(of: MiniWorkoutBar(workout: workout, timer: .shared) {})
            // MainTabView leaves 8 pt between the two bars.
            assertClear(screen, bars: miniBar + 8 + tabBar, "\(tab.title) tab, minimised workout")
        }
    }

    /// Measured apart from MainTabView, so a height it got wrong or missed fails here.
    private func height(of bar: some View) -> CGFloat {
        UIHostingController(rootView: bar).sizeThatFits(in: HostedScreen.size).height
    }

    private func assertClear(_ screen: HostedScreen, bars: CGFloat, _ state: String) {
        // The bars hang from the bottom safe area, so the strip below them counts as covered too.
        let isClear = holds {
            guard let inset = screen.bottomInset else { return false }
            let covered = screen.safeArea + bars
            return inset >= covered && inset <= covered + 60
        }
        let covered = screen.safeArea + bars
        XCTAssertTrue(isClear, "\(state): bottom inset \(screen.bottomInset ?? -1), wanted \(covered) to \(covered + 60) "
            + "(bars \(bars) + safe area \(screen.safeArea)); \(screen.details)")
    }
}

/// A view laid out at 375 x 812 whatever phone is simulated.
@MainActor
private struct HostedScreen {
    static let size = CGSize(width: 375, height: 812)

    private let window: UIWindow
    private let host: UIViewController
    private let previousKeyWindow: UIWindow?

    init(_ view: some View) throws {
        let scenes = { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene } }
        _ = holds { !scenes().isEmpty }
        let scene = try XCTUnwrap(scenes().first, "the app under test has no window scene")
        previousKeyWindow = scene.keyWindow
        window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()

        // Not active, so the Pulse tab can't start a sync.
        host = UIHostingController(rootView: view.environment(\.scenePhase, .inactive))
        root.addChild(host)
        // On the screen's bottom edge, to get the phone's real home indicator inset.
        host.view.frame = CGRect(origin: CGPoint(x: 0, y: window.bounds.height - Self.size.height), size: Self.size)
        host.view.autoresizingMask = []
        root.view.addSubview(host.view)
        host.didMove(toParent: root)
    }

    var safeArea: CGFloat { host.view.safeAreaInsets.bottom }

    /// How far above the bottom edge the last row can be scrolled.
    var bottomInset: CGFloat? {
        guard let scroll else { return nil }
        return Self.size.height - scroll.convert(scroll.bounds, to: host.view).maxY + scroll.adjustedContentInset.bottom
    }

    var details: String {
        guard let scroll else { return "no scroll view found" }
        return "scroll view \(scroll.convert(scroll.bounds, to: host.view)), adjusted inset \(scroll.adjustedContentInset.bottom), "
            + "content inset \(scroll.contentInset.bottom), content height \(scroll.contentSize.height)"
    }

    /// The tallest one: rows that scroll sideways are scroll views too.
    private var scroll: UIScrollView? {
        Self.scrollViews(in: host.view).max { $0.bounds.height < $1.bounds.height }
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        if let scroll = view as? UIScrollView { return [scroll] }
        return view.subviews.flatMap { scrollViews(in: $0) }
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
        previousKeyWindow?.makeKey()
    }
}

/// Spins the run loop until `condition` holds for a few turns in a row, so a layout that is still
/// moving doesn't count, and gives up after ten seconds.
@MainActor
private func holds(_ condition: () -> Bool) -> Bool {
    let deadline = Date(timeIntervalSinceNow: 10)
    var turns = 0
    while turns < 5 {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        if condition() {
            turns += 1
        } else if Date.now < deadline {
            turns = 0
        } else {
            return false
        }
    }
    return true
}
