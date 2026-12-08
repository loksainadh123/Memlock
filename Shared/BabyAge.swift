import Foundation

/// Turns a birthday into friendly ages, like a parent would say them:
/// "Newborn", "12 days old", "3 weeks old", "4 months old", "1 year, 2 mo old".
/// Shared by the app and the widgets.
nonisolated enum BabyAge {
    /// Whole days from the day of birth to `date` (0 on the day of birth), or nil before birth.
    static func days(birthday: Date, at date: Date, calendar: Calendar = .current) -> Int? {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: birthday),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        return days >= 0 ? days : nil
    }

    static func text(birthday: Date, at date: Date, calendar: Calendar = .current) -> String? {
        guard let days = days(birthday: birthday, at: date, calendar: calendar) else { return nil }
        switch days {
        case 0:
            return "Newborn"
        case 1..<14:
            return days == 1 ? "1 day old" : "\(days) days old"
        case 14..<56:
            return "\(days / 7) weeks old"
        default:
            let parts = calendar.dateComponents([.year, .month], from: calendar.startOfDay(for: birthday),
                                                to: calendar.startOfDay(for: date))
            let years = parts.year ?? 0
            let months = parts.month ?? 0
            if years == 0 { return months == 1 ? "1 month old" : "\(months) months old" }
            let yearText = years == 1 ? "1 year" : "\(years) years"
            return months == 0 ? "\(yearText) old" : "\(yearText), \(months) mo old"
        }
    }

    /// "Day 23" through the first year (the day of birth is Day 1), otherwise nil.
    static func dayLabel(birthday: Date, at date: Date, calendar: Calendar = .current) -> String? {
        guard let days = days(birthday: birthday, at: date, calendar: calendar), days < 365 else { return nil }
        return "Day \(days + 1)"
    }

    /// "Day 23 · 3 weeks old", or just the age after the first year.
    static func fullText(birthday: Date, at date: Date, calendar: Calendar = .current) -> String? {
        guard let age = text(birthday: birthday, at: date, calendar: calendar) else { return nil }
        guard let day = dayLabel(birthday: birthday, at: date, calendar: calendar) else { return age }
        return "\(day) · \(age)"
    }
}
