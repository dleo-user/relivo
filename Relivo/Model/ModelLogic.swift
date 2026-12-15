import Foundation
import SwiftData

// MARK: - Contact

extension RelivoSchemaV1.Contact {
    var gender: Gender {
        get { Gender(rawValue: genderRaw) ?? .unspecified }
        set { genderRaw = newValue.rawValue }
    }

    var displayName: String {
        let full = [firstName, lastName]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !full.isEmpty { return full }
        return nickname.isEmpty ? "Без імені" : nickname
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
    var effectiveFrequencyDays: Int? {
        if let frequencyDays, frequencyDays > 0 { return frequencyDays }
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
    func logInteraction(_ kind: InteractionKind, date: Date = .now, note: String = "", in context: ModelContext) -> Interaction {
        let interaction = Interaction(date: date, kindRaw: kind.rawValue, note: note)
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

extension RelivoSchemaV1.Interaction {
    var kind: InteractionKind {
        get { InteractionKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
}

// MARK: - FamilyLink

extension RelivoSchemaV1.FamilyLink {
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

extension RelivoSchemaV1.ImportantDate {
    var kind: ImportantDateKind {
        get { ImportantDateKind(rawValue: kindRaw) ?? .custom }
        set { kindRaw = newValue.rawValue }
    }

    var displayTitle: String {
        if kind == .custom { return title.isEmpty ? "Подія" : title }
        if !title.isEmpty { return "\(kind.title): \(title)" }
        return kind.title
    }

    /// Найближча дата події від сьогодні (включно) або `nil`, якщо одноразова вже минула.
    func nextOccurrence(from now: Date = .now, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: now)
        if repeatsYearly {
            let thisYear = calendar.component(.year, from: today)
            for year in [thisYear, thisYear + 1] {
                if let date = Self.makeDate(year: year, month: month, day: day, calendar: calendar), date >= today {
                    return date
                }
            }
            return nil
        }
        guard let year, let date = Self.makeDate(year: year, month: month, day: day, calendar: calendar) else { return nil }
        return date >= today ? date : nil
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

extension RelivoSchemaV1.ContactTag {
    static let palette: [String] = [
        "#4C1BF0", "#008EFE", "#8A10FD", "#FF2D55", "#FF9500",
        "#34C759", "#00C7BE", "#FFCC00", "#AF52DE", "#8E8E93",
    ]
}
