import Foundation
import SwiftData

/// Демо-дані, щоб одразу побачити, як працює застосунок.
///
/// Усі люди вигадані. Кожен запис позначений `isDemo`, тож у списках він має
/// позначку [Demo], а тумблер у Налаштуваннях прибирає все разом.
@MainActor
enum SampleData {
    /// Позначка біля імен і міток демо-даних.
    nonisolated static let marker = "[Demo]"

    static func hasDemo(in context: ModelContext) -> Bool {
        let contacts = FetchDescriptor<Contact>(predicate: #Predicate { $0.isDemo == true })
        let tags = FetchDescriptor<ContactTag>(predicate: #Predicate { $0.isDemo == true })
        return ((try? context.fetchCount(contacts)) ?? 0) + ((try? context.fetchCount(tags)) ?? 0) > 0
    }

    static func populate(in context: ModelContext) {
        let calendar = Calendar.current
        let now = Date()
        func daysAgo(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: now) ?? now }

        let close = ContactTag(name: L("Близькі друзі"), colorHex: "#FF2D55", defaultFrequencyDays: 7, sortOrder: 100)
        let family = ContactTag(name: L("Родина"), colorHex: "#FF9500", defaultFrequencyDays: 14, sortOrder: 101)
        let work = ContactTag(name: L("Робота"), colorHex: "#008EFE", defaultFrequencyDays: 30, sortOrder: 102)
        let uni = ContactTag(name: L("Університет"), colorHex: "#8A10FD", defaultFrequencyDays: 90, sortOrder: 103)
        for tag in [close, family, work, uni] {
            tag.isDemo = true
            context.insert(tag)
        }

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
            Seed(first: "Андрій", last: "Коваленко", gender: .male, tags: [close], lastContactDaysAgo: 10, kind: .meeting, note: L("Кава на Подолі, розповідав про новий проєкт")),
            Seed(first: "Оля", last: "Коваленко", gender: .female, tags: [close], lastContactDaysAgo: 7, kind: .message, note: ""),
            Seed(first: "Тетяна", last: "Руденко", gender: .female, tags: [family], lastContactDaysAgo: 12, kind: .call, note: L("Питала про свята")),
            Seed(first: "Ігор", last: "Шевчук", gender: .male, tags: [work], lastContactDaysAgo: 26, kind: .call, note: ""),
            Seed(first: "Дарина", last: "Мельник", gender: .female, tags: [uni, close], lastContactDaysAgo: 3, kind: .meeting, note: L("Ходили на концерт")),
            Seed(first: "Максим", last: "Бондар", gender: .male, tags: [uni], lastContactDaysAgo: 120, kind: .message, note: ""),
        ]

        var created: [String: Contact] = [:]
        for seed in seeds {
            let contact = Contact(firstName: seed.first, lastName: seed.last)
            contact.isDemo = true
            contact.gender = seed.gender
            contact.createdAt = daysAgo(seed.lastContactDaysAgo + 1)
            context.insert(contact)
            contact.tags = seed.tags
            contact.logInteraction(seed.kind, date: daysAgo(seed.lastContactDaysAgo), note: seed.note, in: context)
            created[seed.first] = contact
        }

        if let andriy = created["Андрій"], let olya = created["Оля"] {
            andriy.addRelative(olya, role: .partner, partnerStatus: .spouse, in: context)
            andriy.phone = "+380 00 000 00 00"
            andriy.telegram = "@demo_andriy"
            andriy.viber = "+380 00 000 00 00"
            andriy.messengerOrderRaw = "telegram,viber"

            // Простий запис у родинному дереві: мама Андрія з днем народження.
            let mother = Contact(firstName: "Галина", lastName: "Коваленко", isFullContact: false)
            mother.isDemo = true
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

            // Подія на кілька днів: показує проміжок дат.
            let start = calendar.date(byAdding: .day, value: 20, to: now) ?? now
            let s = calendar.dateComponents([.year, .month, .day], from: start)
            let trip = ImportantDate(kindRaw: ImportantDateKind.custom.rawValue, title: L("Поїздка в Карпати"), day: s.day ?? 1, month: s.month ?? 1, year: s.year, repeatsYearly: false)
            trip.durationDays = 4
            context.insert(trip)
            daryna.importantDates.append(trip)
        }

        try? context.save()
    }

    /// Прибирає всі демо-записи. Історія, дати й родинні зв'язки демо-людей зникають разом з ними.
    static func remove(in context: ModelContext) {
        let contacts = (try? context.fetch(FetchDescriptor<Contact>(predicate: #Predicate { $0.isDemo == true }))) ?? []
        let tags = (try? context.fetch(FetchDescriptor<ContactTag>(predicate: #Predicate { $0.isDemo == true }))) ?? []
        contacts.forEach { context.delete($0) }
        tags.forEach { context.delete($0) }
        try? context.save()
    }

    /// До версії 0.4 демо-дані не мали позначки. Якщо на телефоні лежить старий
    /// набір прикладів (його видно за вигаданим номером Андрія), позначаємо його один раз.
    static func markLegacyDemo(in context: ModelContext) {
        let key = "demo.legacyChecked"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        defer { UserDefaults.standard.set(true, forKey: key) }

        let legacyPeople: Set<String> = ["Андрій Коваленко", "Оля Коваленко", "Мама", "Ігор Шевчук", "Дарина Мельник", "Максим Бондар"]
        let legacyTags: Set<String> = ["Близькі друзі", "Родина", "Робота", "Університет"]

        let all = (try? context.fetch(FetchDescriptor<Contact>())) ?? []
        let full = all.filter { $0.isFullContact && legacyPeople.contains($0.plainName) }
        guard full.contains(where: { $0.plainName == "Андрій Коваленко" && $0.phone == "+380 67 000 00 00" }) else { return }

        for contact in full { contact.isDemo = true }
        if let andriy = full.first(where: { $0.plainName == "Андрій Коваленко" }) {
            for relation in andriy.familyRelations where !relation.other.isFullContact && relation.other.plainName == "Галина Коваленко" {
                relation.other.isDemo = true
            }
        }
        let tags = (try? context.fetch(FetchDescriptor<ContactTag>())) ?? []
        for tag in tags where legacyTags.contains(tag.name) {
            // Мітку позначаємо демо, лише якщо нею користуються тільки демо-люди.
            if tag.contacts.allSatisfy(\.isDemo) { tag.isDemo = true }
        }
        try? context.save()
    }
}
