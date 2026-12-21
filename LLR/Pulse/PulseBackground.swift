import BackgroundTasks
import Foundation

/// Asks iOS to refresh Pulse before the morning. iOS decides if and when that happens, so opening
/// the tab still syncs on its own.
enum PulseBackground {
    static let identifier = "com.sabinbobu.llr.pulse-refresh"

    @MainActor static func schedule() {
        guard PulseModel.shared.isConnected else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = nextRun(after: .now)
        // Fails on the simulator and when Background App Refresh is off; neither needs handling.
        try? BGTaskScheduler.shared.submit(request)
    }

    /// 6 in the morning when that is near, otherwise in four hours: last night's sleep is what people
    /// open the tab for, but the watch may upload it later in the day.
    static func nextRun(after now: Date, calendar: Calendar = .current) -> Date {
        let soon = now.addingTimeInterval(4 * 3600)
        guard let morning = calendar.nextDate(after: now, matching: DateComponents(hour: 6), matchingPolicy: .nextTime) else { return soon }
        return calendar.component(.hour, from: now) >= 20 || morning < soon ? morning : soon
    }

    @MainActor static func run() async {
        // Before the work, so a run that iOS cuts short still has a successor.
        schedule()
        await PulseModel.shared.refreshInBackground()
    }
}
