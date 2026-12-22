import Foundation

/// Garmin's JSON to rows, field for field as documented in Garmin-mcp's `docs/garmin-fields.md`.
/// A body of an unexpected shape gives no rows rather than an error: the raw copy is kept, so a
/// corrected parser can replay it.
enum PulseParser {
    /// Bump when a mapping changes; the next launch replays the raw files.
    static let version = 2

    static func days(_ body: Data) -> [PulseDay] {
        items(object(json(body))?["data"]).compactMap { item in
            guard let day = day(item["calendarDate"]) else { return nil }
            let minutes = object(item["intensityMinutes"]), battery = object(item["bodyBattery"])
            return PulseDay(
                day: day,
                steps: int(object(object(item["movement"])?["steps"])?["value"]),
                moderateMinutes: int(minutes?["moderate"]), vigorousMinutes: int(minutes?["vigorous"]),
                restingHr: int(object(item["heartRate"])?["restingValue"]),
                stress: int(object(item["stress"])?["avgLevel"]),
                batteryHigh: int(battery?["maxValue"]), batteryLow: int(battery?["minValue"]),
                activeKcal: int(object(item["calories"])?["burnedActive"])
            )
        }
    }

    static func nights(_ body: Data) -> [PulseNight] {
        items(json(body)).compactMap { item in
            // No start time means no sleep was recorded that night.
            guard let day = day(item["calendarDate"]), let start = instant(item["sleepStartTimestampGMT"]) else { return nil }
            func minutes(_ key: String) -> Double? { number(item[key]).map { $0 / 60 } }
            // "Local" timestamps hold the wall clock as if it were UTC, so this is a plain difference.
            func fromMidnight(_ key: String) -> Double? { number(item[key]).map { $0 / 60_000 - Double(day) * 1440 } }
            return PulseNight(
                day: day, start: start, end: instant(item["sleepEndTimestampGMT"]), minutes: minutes("sleepTimeSeconds"),
                deep: minutes("deepSleepSeconds"), light: minutes("lightSleepSeconds"),
                rem: minutes("remSleepSeconds"), awake: minutes("awakeSleepSeconds"),
                score: int(object(object(item["sleepScores"])?["overall"])?["value"]),
                respiration: number(item["averageRespirationValue"]),
                bedtime: fromMidnight("sleepStartTimestampLocal"), wake: fromMidnight("sleepEndTimestampLocal")
            )
        }
    }

    static func hrv(_ body: Data) -> [PulseHrv] {
        items(object(json(body))?["hrvSummaries"]).compactMap { item in
            guard let day = day(item["calendarDate"]) else { return nil }
            let baseline = object(item["baseline"])
            return PulseHrv(day: day, lastNight: number(item["lastNightAvg"]), weekly: number(item["weeklyAvg"]),
                            garminLow: number(baseline?["balancedLow"]), garminHigh: number(baseline?["balancedUpper"]),
                            status: text(item["status"]))
        }
    }

    static func activities(_ body: Data) -> [PulseActivity] {
        items(json(body)).compactMap { item in
            guard let id = int(item["activityId"]).map(String.init) ?? text(item["activityId"]),
                  let local = text(item["startTimeLocal"]), let day = day(String(local.prefix(10))),
                  let start = text(item["startTimeGMT"]).flatMap(utcDate) else { return nil }
            let zones = (1...5).map { number(item["hrTimeInZone_\($0)"]) }
            return PulseActivity(
                id: id, day: day, start: start, type: text(object(item["activityType"])?["typeKey"]),
                name: text(item["activityName"]), seconds: number(item["duration"]), metres: number(item["distance"]),
                averageHr: int(item["averageHR"]), maxHr: int(item["maxHR"]), kcal: int(item["calories"]),
                zones: zones.allSatisfy { $0 == nil } ? nil : zones
            )
        }
    }

    static func vo2(_ body: Data) -> [PulseVo2] {
        items(json(body)).compactMap { item in
            let generic = object(item["generic"])
            guard let day = day(generic?["calendarDate"]), let sport = text(generic?["sport"]),
                  let value = number(generic?["vo2MaxPreciseValue"]) ?? number(generic?["vo2MaxValue"]) else { return nil }
            return PulseVo2(day: day, sport: sport.lowercased(), value: value)
        }
    }

    /// A sample about every two minutes, as [milliseconds, bpm]; bpm is null while the watch is off.
    static func heartRate(_ body: Data) -> [PulseHeartSample] {
        (object(json(body))?["heartRateValues"] as? [Any] ?? []).compactMap { pair in
            guard let pair = pair as? [Any], pair.count == 2, let time = instant(pair[0]), let bpm = int(pair[1]) else { return nil }
            return PulseHeartSample(time: time, bpm: bpm)
        }
    }

    /// Items on an activity page, parsed or not, so paging doesn't stop early on a malformed one.
    static func count(_ body: Data) -> Int { (json(body) as? [Any])?.count ?? 0 }

    private static func json(_ body: Data) -> Any? { try? JSONSerialization.jsonObject(with: body) }
    private static func object(_ value: Any?) -> [String: Any]? { value as? [String: Any] }
    private static func items(_ value: Any?) -> [[String: Any]] { (value as? [Any])?.compactMap { $0 as? [String: Any] } ?? [] }
    private static func text(_ value: Any?) -> String? { (value as? String).flatMap { $0.isEmpty ? nil : $0 } }
    private static func day(_ value: Any?) -> Int? { text(value).flatMap(PulseDate.number) }
    private static func instant(_ value: Any?) -> Date? { number(value).map { Date(timeIntervalSince1970: $0 / 1000) } }
    private static func int(_ value: Any?) -> Int? { number(value).flatMap { Int(exactly: $0.rounded()) } }

    private static func number(_ value: Any?) -> Double? {
        // JSON booleans also bridge to NSNumber and would read as 0 and 1. No field read here can be
        // negative, so a negative number is a "not measured" marker.
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite, number.doubleValue >= 0 else { return nil }
        return number.doubleValue
    }

    /// "2026-12-20 05:12:34" or "2026-12-20T05:12:34.0": UTC, with no zone written.
    private static func utcDate(_ text: String) -> Date? {
        let clock = text.dropFirst(11).prefix(8).split(separator: ":").compactMap { Int($0) }
        guard let day = PulseDate.number(String(text.prefix(10))), clock.count == 3 else { return nil }
        return Date(timeIntervalSince1970: Double(day * 86_400 + clock[0] * 3600 + clock[1] * 60 + clock[2]))
    }
}
