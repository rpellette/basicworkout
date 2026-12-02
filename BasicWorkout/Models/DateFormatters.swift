import Foundation

enum DateFormatters {
    static let posixLocale = Locale(identifier: "en_US_POSIX")

    static func nowMs() -> Double {
        Date().timeIntervalSince1970 * 1000.0
    }

    static func dateFromTimestamp(_ ts: Double) -> Date {
        // Support both millisecond timestamps (default) and second timestamps
        if ts > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: ts / 1000.0)
        }
        return Date(timeIntervalSince1970: ts)
    }

    static func dayKey(from date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    static func date(fromDayKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        return calendar.date(from: comps)
    }

    static func timeString(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }

    static func dateFromTimeString(_ hhmm: String, on baseDate: Date = Date(), calendar: Calendar = .current) -> Date {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        let h = parts.count >= 1 ? parts[0] : 7
        let m = parts.count >= 2 ? parts[1] : 0
        var comps = calendar.dateComponents([.year, .month, .day], from: baseDate)
        comps.hour = h
        comps.minute = m
        comps.second = 0
        return calendar.date(from: comps) ?? baseDate
    }

    static func displayTime(_ hhmm: String) -> String {
        let date = dateFromTimeString(hhmm)
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func formatClock(_ totalSeconds: Int) -> String {
        let s = max(0, totalSeconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, sec)
        }
        return String(format: "%d:%02d", m, sec)
    }

    static func formatDurationShort(_ totalSeconds: Int) -> String {
        let s = max(0, totalSeconds)
        if s < 60 { return "\(s)s" }
        let m = s / 60
        let rem = s % 60
        if rem == 0 { return "\(m)m" }
        return "\(m)m \(rem)s"
    }

    static func friendlyDayLabel(for date: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f.string(from: date)
    }

    static func friendlyDayLabel(forDayKey key: String, calendar: Calendar = .current) -> String {
        guard let date = date(fromDayKey: key, calendar: calendar) else { return key }
        return friendlyDayLabel(for: date, calendar: calendar)
    }

    static func isoTimestamp(from date: Date = Date()) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: date)
    }
}
