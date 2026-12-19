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
    /// Початок події (для багатоденної, що вже триває, може бути в минулому).
    let on: Date
    let daysLeft: Int

    /// «сьогодні, 15 грудня», «через 3 дні, 12–15 березня» або «триває до 15 березня».
    var whenText: String {
        if date.isOngoing(start: on) {
            return L("триває до %@", date.endDate(from: on).dayMonth)
        }
        return "\(RelativeDay.phrase(daysLeft)), \(date.dateText(from: on))"
    }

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
                // Багатоденна подія, що вже триває, рахується як сьогоднішня.
                let days = max(0, RelativeDay.daysBetween(now, next, calendar: calendar))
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
