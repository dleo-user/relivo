import Foundation
import SwiftData

// MARK: - Contact

extension Contact {
    var gender: Gender {
        get { Gender(rawValue: genderRaw) ?? .unspecified }
        set { genderRaw = newValue.rawValue }
    }

    /// Ім'я для показу. Демо-контакти завжди мають позначку [Demo], яку не можна стерти.
    var displayName: String {
        isDemo ? "\(plainName) \(SampleData.marker)" : plainName
    }

    /// Ім'я без позначки демо.
    var plainName: String {
        let full = [firstName, lastName]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !full.isEmpty { return full }
        return nickname.isEmpty ? L("Без імені") : nickname
    }

    var initials: String {
        let parts = [firstName, lastName].filter { !$0.isEmpty }
        let source = parts.isEmpty ? [nickname] : parts
        let letters = source.compactMap { $0.first }.prefix(2)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }

    var sortedInteractions: [Interaction] {
        interactions.sorted { $0.date > $1.date }
    }

    var lastInteraction: Interaction? {
        interactions.max { $0.date < $1.date }
    }

    var sortedTags: [ContactTag] {
        tags.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    var sortedCustomFields: [CustomField] {
        customFields.sorted { $0.sortOrder < $1.sortOrder }
    }

    var birthday: ImportantDate? {
        importantDates.first { $0.kind == .birthday }
    }

    /// Власна частота або найчастіша з частот міток.
    /// `frequencyDays == 0` — нагадування для цієї людини вимкнено, навіть якщо мітка має частоту.
    var effectiveFrequencyDays: Int? {
        if let frequencyDays {
            return frequencyDays > 0 ? frequencyDays : nil
        }
        return tags.compactMap(\.defaultFrequencyDays).filter { $0 > 0 }.min()
    }

    /// Мітка, з якої взято частоту (якщо власної немає).
    var frequencySourceTag: ContactTag? {
        guard frequencyDays == nil, let days = effectiveFrequencyDays else { return nil }
        return sortedTags.first { $0.defaultFrequencyDays == days }
    }

    /// Дата, коли варто зв'язатися: остання взаємодія + частота (або «відкладено до»).
    func dueDate(calendar: Calendar = .current) -> Date? {
        guard isFullContact, let days = effectiveFrequencyDays else { return nil }
        let base = calendar.startOfDay(for: lastInteraction?.date ?? createdAt)
        var due = calendar.date(byAdding: .day, value: days, to: base) ?? base
        if let snoozedUntil {
            due = max(due, calendar.startOfDay(for: snoozedUntil))
        }
        return due
    }

    /// Скільки днів до терміну (від'ємне — прострочено).
    func daysUntilDue(from now: Date = .now, calendar: Calendar = .current) -> Int? {
        guard let due = dueDate(calendar: calendar) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: due).day
    }

    /// Тип для швидкого запису «зв'язався»: як минулого разу, інакше повідомлення.
    var defaultInteractionKind: InteractionKind {
        lastInteraction?.kind ?? .message
    }

    @discardableResult
    func logInteraction(_ kind: InteractionKind, channel: MessageChannel? = nil, date: Date = .now, note: String = "", in context: ModelContext) -> Interaction {
        let interaction = Interaction(date: date, kindRaw: InteractionKind.raw(kind, channel: channel), note: note)
        context.insert(interaction)
        interactions.append(interaction)
        snoozedUntil = nil
        return interaction
    }

    func snooze(days: Int, from now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        snoozedUntil = calendar.date(byAdding: .day, value: days, to: today)
    }

    /// Усі родинні зв'язки з точки зору цієї людини (обидва боки).
    var familyRelations: [FamilyRelation] {
        let direct = familyLinks.compactMap { link -> FamilyRelation? in
            guard let other = link.relative else { return nil }
            return FamilyRelation(id: link.id, role: link.role, partnerStatus: link.partnerStatus, customLabel: link.customLabel, other: other)
        }
        let inverse = familyBacklinks.compactMap { link -> FamilyRelation? in
            guard let other = link.person else { return nil }
            return FamilyRelation(id: link.id, role: link.role.inverse, partnerStatus: link.partnerStatus, customLabel: nil, other: other)
        }
        return direct + inverse
    }

    /// Додає родича: `relative` стає `role` для цієї людини.
    @discardableResult
    func addRelative(_ relative: Contact, role: FamilyRole, partnerStatus: PartnerStatus? = nil, customLabel: String? = nil, in context: ModelContext) -> FamilyLink {
        let raw = role == .other ? FamilyLink.otherPrefix + (customLabel ?? "") : role.rawValue
        let link = FamilyLink(roleRaw: raw, partnerStatusRaw: partnerStatus?.rawValue)
        context.insert(link)
        link.person = self
        link.relative = relative
        return link
    }
}

struct FamilyRelation: Identifiable {
    let id: UUID
    let role: FamilyRole
    let partnerStatus: PartnerStatus?
    /// Власна назва для `other` («Тітка»), лише з боку того, хто її задав.
    let customLabel: String?
    let other: Contact

    var label: String {
        if role == .other, let customLabel, !customLabel.isEmpty { return customLabel }
        return role.label(for: other.gender, partnerStatus: partnerStatus)
    }
}

// MARK: - Interaction

extension Interaction {
    /// Тип зберігається як `message` або `message:telegram` (з каналом), тож схему даних міняти не треба.
    var kind: InteractionKind {
        get { InteractionKind(rawValue: kindParts.kind) ?? .other }
        set { kindRaw = InteractionKind.raw(newValue, channel: channel) }
    }

    /// Через що саме: месенджер або SMS.
    var channel: MessageChannel? {
        get { kindParts.channel.flatMap(MessageChannel.init(rawValue:)) }
        set { kindRaw = InteractionKind.raw(kind, channel: newValue) }
    }

    /// «Повідомлення · Telegram» або просто «Зустріч».
    var title: String {
        guard let channel else { return kind.title }
        return "\(kind.title) · \(channel.title)"
    }

    private var kindParts: (kind: String, channel: String?) {
        let parts = kindRaw.split(separator: ":", maxSplits: 1).map(String.init)
        return (parts.first ?? kindRaw, parts.count > 1 ? parts[1] : nil)
    }
}

extension InteractionKind {
    static func raw(_ kind: InteractionKind, channel: MessageChannel?) -> String {
        guard let channel else { return kind.rawValue }
        return "\(kind.rawValue):\(channel.rawValue)"
    }
}

// MARK: - FamilyLink

extension FamilyLink {
    /// Інший родич зберігається як `other:Тітка`, тож схему даних міняти не треба.
    static let otherPrefix = "other:"

    var role: FamilyRole {
        get {
            if roleRaw.hasPrefix(Self.otherPrefix) { return .other }
            return FamilyRole(rawValue: roleRaw) ?? .sibling
        }
        set { roleRaw = newValue.rawValue }
    }

    var customLabel: String? {
        guard roleRaw.hasPrefix(Self.otherPrefix) else { return nil }
        let label = String(roleRaw.dropFirst(Self.otherPrefix.count)).trimmingCharacters(in: .whitespaces)
        return label.isEmpty ? nil : label
    }

    var partnerStatus: PartnerStatus? {
        get { partnerStatusRaw.flatMap(PartnerStatus.init(rawValue:)) }
        set { partnerStatusRaw = newValue?.rawValue }
    }
}

// MARK: - ImportantDate

extension ImportantDate {
    var kind: ImportantDateKind {
        get { ImportantDateKind(rawValue: kindRaw) ?? .custom }
        set { kindRaw = newValue.rawValue }
    }

    var displayTitle: String {
        if kind == .custom { return title.isEmpty ? L("Подія") : title }
        if !title.isEmpty { return "\(kind.title): \(title)" }
        return kind.title
    }

    /// Подія триває кілька днів.
    var isRange: Bool { durationDays > 1 }

    /// Останній день події, що починається `start`.
    func endDate(from start: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: max(durationDays, 1) - 1, to: start) ?? start
    }

    /// Чи триває подія, що почалася `start`, у день `now` (уже почалася, ще не скінчилася).
    func isOngoing(start: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        return isRange && start < today && endDate(from: start, calendar: calendar) >= today
    }

    /// «12–15 березня» або «30 березня – 2 квітня»; для одного дня — «12 березня».
    func dateText(from start: Date, calendar: Calendar = .current) -> String {
        guard isRange else { return start.dayMonth }
        let end = endDate(from: start, calendar: calendar)
        if calendar.component(.month, from: start) == calendar.component(.month, from: end) {
            return "\(calendar.component(.day, from: start))–\(end.dayMonth)"
        }
        return "\(start.dayMonth) – \(end.dayMonth)"
    }

    /// Початок найближчої події, яка ще не скінчилася (може бути в минулому, якщо
    /// багатоденна подія вже триває), або `nil`, якщо одноразова вже минула.
    func nextOccurrence(from now: Date = .now, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: now)
        if repeatsYearly {
            let thisYear = calendar.component(.year, from: today)
            for year in [thisYear - 1, thisYear, thisYear + 1] {
                if let date = Self.makeDate(year: year, month: month, day: day, calendar: calendar),
                   endDate(from: date, calendar: calendar) >= today {
                    return date
                }
            }
            return nil
        }
        guard let year, let date = Self.makeDate(year: year, month: month, day: day, calendar: calendar) else { return nil }
        return endDate(from: date, calendar: calendar) >= today ? date : nil
    }

    /// Скільки років виповнюється в найближчу дату (якщо відомий рік).
    func turningAge(on date: Date, calendar: Calendar = .current) -> Int? {
        guard let year else { return nil }
        let age = calendar.component(.year, from: date) - year
        return age > 0 ? age : nil
    }

    /// 29 лютого в невисокосний рік переноситься на 28 лютого.
    static func makeDate(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
        var components = DateComponents(year: year, month: month, day: day)
        if let date = calendar.date(from: components), calendar.component(.day, from: date) == day {
            return date
        }
        components.day = day - 1
        return calendar.date(from: components)
    }
}

// MARK: - ContactTag

extension ContactTag {
    /// Назва для показу: демо-мітки мають позначку [Demo].
    var displayName: String {
        isDemo ? "\(name) \(SampleData.marker)" : name
    }

    static let palette: [String] = [
        "#4C1BF0", "#008EFE", "#8A10FD", "#FF2D55", "#FF9500",
        "#34C759", "#00C7BE", "#FFCC00", "#AF52DE", "#8E8E93",
    ]
}
