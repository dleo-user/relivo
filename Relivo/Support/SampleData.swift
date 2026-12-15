import Foundation
import SwiftData

/// Приклад даних, щоб одразу побачити, як працює головний екран.
@MainActor
enum SampleData {
    static func populate(in context: ModelContext) {
        let calendar = Calendar.current
        let now = Date()
        func daysAgo(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: now) ?? now }

        let close = ContactTag(name: "Близькі друзі", colorHex: "#FF2D55", defaultFrequencyDays: 7, sortOrder: 0)
        let family = ContactTag(name: "Родина", colorHex: "#FF9500", defaultFrequencyDays: 14, sortOrder: 1)
        let work = ContactTag(name: "Робота", colorHex: "#008EFE", defaultFrequencyDays: 30, sortOrder: 2)
        let uni = ContactTag(name: "Університет", colorHex: "#8A10FD", defaultFrequencyDays: 90, sortOrder: 3)
        [close, family, work, uni].forEach { context.insert($0) }

        struct Seed {
            let first: String
            let last: String
            let gender: Gender
            let tags: [ContactTag]
            let lastContactDaysAgo: Int
            let kind: InteractionKind
            let note: String
        }

        let seeds = [
            Seed(first: "Андрій", last: "Коваленко", gender: .male, tags: [close], lastContactDaysAgo: 10, kind: .meeting, note: "Кава на Подолі, розповідав про новий проєкт"),
            Seed(first: "Оля", last: "Коваленко", gender: .female, tags: [close], lastContactDaysAgo: 7, kind: .message, note: ""),
            Seed(first: "Мама", last: "", gender: .female, tags: [family], lastContactDaysAgo: 12, kind: .call, note: "Питала про свята"),
            Seed(first: "Ігор", last: "Шевчук", gender: .male, tags: [work], lastContactDaysAgo: 26, kind: .call, note: ""),
            Seed(first: "Дарина", last: "Мельник", gender: .female, tags: [uni, close], lastContactDaysAgo: 3, kind: .meeting, note: "Ходили на концерт"),
            Seed(first: "Максим", last: "Бондар", gender: .male, tags: [uni], lastContactDaysAgo: 120, kind: .message, note: ""),
        ]

        var created: [String: Contact] = [:]
        for seed in seeds {
            let contact = Contact(firstName: seed.first, lastName: seed.last)
            contact.gender = seed.gender
            contact.createdAt = daysAgo(seed.lastContactDaysAgo + 1)
            context.insert(contact)
            contact.tags = seed.tags
            contact.logInteraction(seed.kind, date: daysAgo(seed.lastContactDaysAgo), note: seed.note, in: context)
            created[seed.first] = contact
        }

        if let andriy = created["Андрій"], let olya = created["Оля"] {
            andriy.addRelative(olya, role: .partner, partnerStatus: .spouse, in: context)
            andriy.phone = "+380 67 000 00 00"
            andriy.telegram = "@andriy"

            // Простий запис у родинному дереві: мама Андрія з днем народження.
            let mother = Contact(firstName: "Галина", lastName: "Коваленко", isFullContact: false)
            mother.gender = .female
            context.insert(mother)
            andriy.addRelative(mother, role: .parent, in: context)
            let soon = calendar.date(byAdding: .day, value: 9, to: now) ?? now
            let c = calendar.dateComponents([.month, .day], from: soon)
            let birthday = ImportantDate(kindRaw: ImportantDateKind.birthday.rawValue, day: c.day ?? 1, month: c.month ?? 1, year: 1968)
            context.insert(birthday)
            mother.importantDates.append(birthday)
        }

        if let daryna = created["Дарина"] {
            let soon = calendar.date(byAdding: .day, value: 4, to: now) ?? now
            let c = calendar.dateComponents([.month, .day], from: soon)
            let birthday = ImportantDate(kindRaw: ImportantDateKind.birthday.rawValue, day: c.day ?? 1, month: c.month ?? 1, year: 1998)
            context.insert(birthday)
            daryna.importantDates.append(birthday)
        }

        try? context.save()
    }
}
