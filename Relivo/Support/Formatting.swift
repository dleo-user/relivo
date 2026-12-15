import Foundation

extension Locale {
    static let ukrainian = Locale(identifier: "uk_UA")
}

enum Plural {
    /// Українські форми множини: 1 день, 2 дні, 5 днів.
    static func uk(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let n10 = abs(n) % 10
        let n100 = abs(n) % 100
        if n10 == 1 && n100 != 11 { return one }
        if (2...4).contains(n10) && !(12...14).contains(n100) { return few }
        return many
    }

    static func days(_ n: Int) -> String { "\(n) \(uk(n, "день", "дні", "днів"))" }
    static func weeks(_ n: Int) -> String { "\(n) \(uk(n, "тиждень", "тижні", "тижнів"))" }
    static func months(_ n: Int) -> String { "\(n) \(uk(n, "місяць", "місяці", "місяців"))" }
    static func years(_ n: Int) -> String { "\(n) \(uk(n, "рік", "роки", "років"))" }
    static func people(_ n: Int) -> String { "\(n) \(uk(n, "людина", "людини", "людей"))" }
}

enum RelativeDay {
    /// Тривалість словами: «3 дні», «2 тижні», «5 місяців», «2 роки».
    static func span(_ days: Int) -> String {
        let d = abs(days)
        switch d {
        case ..<14: return Plural.days(d)
        case ..<60: return Plural.weeks(d / 7)
        case ..<730: return Plural.months(d / 30)
        default: return Plural.years(d / 365)
        }
    }

    /// «сьогодні», «завтра», «через 3 дні», «вчора», «2 тижні тому».
    static func phrase(_ days: Int) -> String {
        switch days {
        case 0: "сьогодні"
        case 1: "завтра"
        case -1: "вчора"
        case 2...: "через \(span(days))"
        default: "\(span(days)) тому"
        }
    }

    static func daysBetween(_ from: Date, _ to: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }
}

extension Date {
    /// «15 грудня»
    var dayMonth: String { formatted(.dateTime.day().month(.wide).locale(.ukrainian)) }
    /// «15 грудня 2026»
    var dayMonthYear: String { formatted(.dateTime.day().month(.wide).year().locale(.ukrainian)) }
    /// «вівторок, 15 грудня»
    var weekdayDayMonth: String { formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ukrainian)) }
    /// «18:30»
    var time: String { formatted(.dateTime.hour().minute().locale(.ukrainian)) }
}
