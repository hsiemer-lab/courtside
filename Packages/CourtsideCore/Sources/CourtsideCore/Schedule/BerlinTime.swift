import Foundation

/// All dates are shown and grouped in Europe/Berlin, independent of the device time zone.
public enum BerlinTime {
    public static let timeZoneIdentifier = "Europe/Berlin"
    // Europe/Berlin is always available in the tz database; fall back to UTC+1 defensively.
    public static let timeZone = TimeZone(identifier: timeZoneIdentifier) ?? TimeZone(secondsFromGMT: 3600) ?? .current
    public static let locale = Locale(identifier: "de_DE")

    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = locale
        return calendar
    }

    public static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    public static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, inSameDayAs: rhs)
    }

    /// `yyyy-MM-dd` in Berlin time, as used by provider queries.
    public static func isoDay(_ date: Date) -> String {
        format(date, "yyyy-MM-dd", posix: true)
    }

    /// e.g. "19:30"
    public static func time(_ date: Date) -> String {
        format(date, "HH:mm")
    }

    /// e.g. "Sa., 29.11."
    public static func shortDay(_ date: Date) -> String {
        format(date, "EEE, dd.MM.")
    }

    /// e.g. "Samstag, 29. November 2026"
    public static func longDay(_ date: Date) -> String {
        format(date, "EEEE, d. MMMM yyyy")
    }

    /// e.g. "29.11.2026, 19:30"
    public static func dateTime(_ date: Date) -> String {
        format(date, "dd.MM.yyyy, HH:mm")
    }

    private static func format(_ date: Date, _ pattern: String, posix: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.locale = posix ? Locale(identifier: "en_US_POSIX") : locale
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
