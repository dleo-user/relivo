import Foundation

/// Найближча важлива дата.
struct EventItem: Identifiable {
    let date: ImportantDate
    /// Чия це дата.
    let owner: Contact
    /// Повний контакт, до якого веде подія: сам власник або друг, чий це родич.
    let contact: Contact
    /// Ким власник доводиться другу, якщо це дата родича («Мама»).
    let relationLabel: String?
    let on: Date
    let daysLeft: Int

    var id: UUID { date.id }

    /// «Мама: Марія» для родича або просто ім'я.
    var ownerTitle: String {
        if let relationLabel { return "\(relationLabel): \(owner.displayName)" }
        return owner.displayName
    }
}

enum UpcomingEvents {
    /// Дати повних контактів і їхніх родичів-записів на `window` днів уперед.
    static func items(
        from dates: [ImportantDate],
        now: Date = .now,
        window: Int,
        notifiableOnly: Bool = false,
        calendar: Calendar = .current
    ) -> [EventItem] {
        dates
            .compactMap { date -> EventItem? in
                guard let owner = date.contact,
                      let next = date.nextOccurrence(from: now, calendar: calendar) else { return nil }
                let days = RelativeDay.daysBetween(now, next, calendar: calendar)
                guard days <= window else { return nil }
                if owner.isFullContact {
                    if notifiableOnly && !owner.notificationsEnabled { return nil }
                    return EventItem(date: date, owner: owner, contact: owner, relationLabel: nil, on: next, daysLeft: days)
                }
                guard let friend = owner.familyRelations
                    .map(\.other)
                    .first(where: { $0.isFullContact && (!notifiableOnly || $0.notificationsEnabled) })
                else { return nil }
                let label = friend.relation(to: owner)?.label
                return EventItem(date: date, owner: owner, contact: friend, relationLabel: label, on: next, daysLeft: days)
            }
            .sorted { $0.daysLeft < $1.daysLeft }
    }
}
