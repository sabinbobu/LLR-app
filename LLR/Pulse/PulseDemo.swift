#if DEBUG
import Foundation

/// Invented data for previews and for launching with `-PulseDemo YES`, so the screens can be
/// checked without a Garmin account. Never compiled into a release build.
enum PulseDemo {
    @MainActor static func model() -> PulseModel {
        let files = PulseFiles(folder: .temporaryDirectory.appending(path: "PulseDemo", directoryHint: .isDirectory))
        files.erase()
        try? files.save(archive(today: PulseDate.day(of: .now)))
        return PulseModel(files: files, credentials: Key(), makeClient: {
            GarminClient(credentials: Key(), transport: { _ in throw GarminError.offline })
        })
    }

    static func archive(today: Int, days: Int = 400) -> PulseArchive {
        var archive = PulseArchive()
        archive.lastSync = .now
        for day in (today - days)...today {
            // Two sines of unrelated length look irregular but give the same data every run.
            let a = sin(Double(day) * 1.7), b = sin(Double(day) * 0.37)
            let midnight = Double(day) * 86_400
            archive.days[day] = PulseDay(day: day, steps: Int(8200 + 2600 * a), moderateMinutes: 14, vigorousMinutes: Int(10 + 9 * b),
                                         restingHr: Int(51 + 2 * a + 1.5 * b), stress: 28, batteryHigh: 84, batteryLow: 22, activeKcal: 620)
            // A few nights without the watch, so gaps show.
            guard day % 23 != 0 else { continue }
            let minutes = 442 + 38 * a + 20 * b
            let bedtime = -35 + 30 * b + (PulseDate.weekday(day) >= 5 ? 55 : 0)
            archive.nights[day] = PulseNight(
                day: day, start: Date(timeIntervalSince1970: midnight + bedtime * 60), end: Date(timeIntervalSince1970: midnight + (bedtime + minutes + 18) * 60),
                minutes: minutes, deep: minutes * 0.19, light: minutes * 0.57, rem: minutes * 0.24, awake: 18,
                score: Int(78 + 9 * a), respiration: 14, bedtime: bedtime, wake: bedtime + minutes + 18)
            archive.hrv[day] = PulseHrv(day: day, lastNight: 61 + 7 * a + 4 * b, weekly: 61, garminLow: 54, garminHigh: 70, status: "BALANCED")
            if [0, 2, 4, 6].contains(PulseDate.weekday(day)) {
                let isRun = PulseDate.weekday(day) == 6
                archive.activities["\(day)"] = PulseActivity(
                    id: "\(day)", day: day, start: Date(timeIntervalSince1970: midnight + 17 * 3600), type: isRun ? "running" : "strength_training",
                    name: isRun ? "Run" : "Strength", seconds: isRun ? 2700 : 3900, metres: isRun ? 7600 : nil,
                    averageHr: Int((isRun ? 148 : 116) + 6 * a), maxHr: isRun ? 184 : 158, kcal: 420, zones: [600, 1200, 600, 200, 60])
                if isRun { archive.vo2.append(PulseVo2(day: day, sport: "running", value: 48 - Double(today - day) * 0.007 + 0.4 * a)) }
            }
        }
        return archive
    }

    private final class Key: GarminCredentialStore, @unchecked Sendable {
        func value(_ account: String) -> String? { account == GarminKeychain.tokenAccount ? nil : "demo" }
        func set(_ value: String, for account: String) {}
    }
}
#endif
