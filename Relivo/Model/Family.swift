import Foundation
import SwiftData

// MARK: - Родинні запити

extension Contact {
    func relations(_ role: FamilyRole) -> [FamilyRelation] {
        familyRelations.filter { $0.role == role }
    }

    var parents: [Contact] { Self.unique(relations(.parent).map(\.other)) }

    var children: [Contact] { Self.unique(relations(.child).map(\.other)) }

    /// Партнери: спершу теперішні, колишні в кінці.
    var partnerRelations: [FamilyRelation] {
        relations(.partner).sorted { lhs, rhs in
            (lhs.partnerStatus == .ex ? 1 : 0) < (rhs.partnerStatus == .ex ? 1 : 0)
        }
    }

    var currentPartner: Contact? {
        partnerRelations.first { $0.partnerStatus != .ex }?.other
    }

    /// Брати й сестри: прямі зв'язки плюс інші діти тих самих батьків.
    var siblings: [Contact] {
        let direct = relations(.sibling).map(\.other)
        let viaParents = parents.flatMap(\.children).filter { $0.id != id }
        return Self.unique(direct + viaParents)
    }

    /// Ким `other` доводиться цій людині (якщо є прямий зв'язок).
    func relation(to other: Contact) -> FamilyRelation? {
        familyRelations.first { $0.other.id == other.id }
    }

    /// Усі прямі зв'язки між цією людиною та `other` (в обидва боки).
    func links(with other: Contact) -> [FamilyLink] {
        familyLinks.filter { $0.relative?.id == other.id } + familyBacklinks.filter { $0.person?.id == other.id }
    }

    var allFamilyLinks: [FamilyLink] { familyLinks + familyBacklinks }

    /// Дні народження прямих родичів (для списку важливих дат друга).
    var relativeBirthdays: [RelativeBirthday] {
        familyRelations.flatMap { relation in
            relation.other.importantDates
                .filter { $0.kind == .birthday }
                .map { RelativeBirthday(date: $0, relation: relation) }
        }
    }

    /// Задає або прибирає день народження.
    func setBirthday(_ date: Date?, yearKnown: Bool, in context: ModelContext, calendar: Calendar = .current) {
        if let date {
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            let year = yearKnown ? c.year : nil
            if let existing = birthday {
                existing.day = c.day ?? 1
                existing.month = c.month ?? 1
                existing.year = year
            } else {
                let b = ImportantDate(kindRaw: ImportantDateKind.birthday.rawValue, day: c.day ?? 1, month: c.month ?? 1, year: year)
                context.insert(b)
                importantDates.append(b)
            }
        } else if let existing = birthday {
            context.delete(existing)
        }
    }

    static func unique(_ list: [Contact]) -> [Contact] {
        var seen = Set<UUID>()
        return list.filter { seen.insert($0.id).inserted }
    }
}

struct RelativeBirthday: Identifiable {
    let date: ImportantDate
    let relation: FamilyRelation
    var id: UUID { date.id }
}

extension FamilyRole {
    static func grandparentLabel(gender: Gender, side: Gender) -> String {
        let base: String = switch gender {
        case .male: L("Дідусь")
        case .female: L("Бабуся")
        case .unspecified: L("Бабуся / дідусь")
        }
        switch side {
        case .female: return L("%@ по мамі", base)
        case .male: return L("%@ по татові", base)
        case .unspecified: return base
        }
    }
}

// MARK: - Зміни в родині

@MainActor
enum FamilyActions {
    /// Робить `relative` родичем `anchor` у ролі `role` і доповнює очевидні зв'язки:
    /// дитина стає дитиною і теперішнього партнера, брат чи сестра отримує тих самих батьків.
    static func connect(
        _ anchor: Contact,
        to relative: Contact,
        as role: FamilyRole,
        partnerStatus: PartnerStatus? = nil,
        customLabel: String? = nil,
        suggestedGender: Gender? = nil,
        in context: ModelContext
    ) {
        guard anchor.id != relative.id else { return }
        if let suggestedGender, suggestedGender != .unspecified, relative.gender == .unspecified {
            relative.gender = suggestedGender
        }
        if anchor.relation(to: relative) == nil {
            anchor.addRelative(
                relative, role: role,
                partnerStatus: role == .partner ? (partnerStatus ?? .spouse) : nil,
                customLabel: role == .other ? customLabel : nil,
                in: context
            )
        }
        switch role {
        case .child:
            if let partner = anchor.currentPartner, partner.id != relative.id, partner.relation(to: relative) == nil {
                partner.addRelative(relative, role: .child, in: context)
            }
        case .sibling:
            for parent in anchor.parents where parent.id != relative.id && parent.relation(to: relative) == nil {
                parent.addRelative(relative, role: .child, in: context)
            }
        case .parent, .partner, .other:
            break
        }
        try? context.save()
    }

    /// Прибирає зв'язок між двома людьми. Простий запис, що лишився без жодного зв'язку, видаляється.
    static func disconnect(_ a: Contact, _ b: Contact, in context: ModelContext) {
        let removed = a.links(with: b)
        let removedIDs = Set(removed.map(\.id))
        for link in removed { context.delete(link) }
        for person in [a, b] where !person.isFullContact {
            let remaining = person.allFamilyLinks.filter { !removedIDs.contains($0.id) }
            if remaining.isEmpty { context.delete(person) }
        }
        try? context.save()
    }
}
