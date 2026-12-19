import Foundation
import SwiftData
import WidgetKit

/// Оновлює зліпок для віджета після змін у базі.
@MainActor
enum WidgetSync {
    /// Скільки людей і подій класти в зліпок (найбільший віджет показує менше).
    private static let limit = 8

    static func update(context: ModelContext, now: Date = .now) {
        let calendar = Calendar.current
        let contacts = (try? context.fetch(FetchDescriptor<Contact>(predicate: #Predicate { $0.isFullContact == true }))) ?? []
        let dates = (try? context.fetch(FetchDescriptor<ImportantDate>())) ?? []

        let people = DueFilter.dueItems(contacts, now: now, calendar: calendar)
            .filter { $0.daysLeft <= HomeView.upcomingWindow }
            .prefix(limit)
            .compactMap { item -> WidgetSnapshot.Person? in
                guard let due = item.contact.dueDate(calendar: calendar) else { return nil }
                return WidgetSnapshot.Person(
                    id: item.contact.id,
                    name: item.contact.plainName,
                    initials: item.contact.initials,
                    dueDate: due,
                    colorIndex: AvatarView.colorIndex(for: item.contact.displayName)
                )
            }

        let events = UpcomingEvents.items(from: dates, now: now, window: HomeView.eventsWindow, calendar: calendar)
            .prefix(limit)
            .map { item in
                WidgetSnapshot.Event(
                    id: item.id,
                    title: item.date.displayTitle,
                    person: item.relationLabel.map { "\($0): \(item.owner.plainName)" } ?? item.owner.plainName,
                    date: item.on,
                    symbol: item.date.kind.symbol
                )
            }

        let snapshot = WidgetSnapshot(generatedAt: now, people: Array(people), events: Array(events), hasContacts: !contacts.isEmpty)
        if SharedStore.write(snapshot) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
