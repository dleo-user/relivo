import SwiftUI

enum InteractionKind: String, CaseIterable, Identifiable, Sendable {
    case call, message, meeting, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .call: "Дзвінок"
        case .message: "Повідомлення"
        case .meeting: "Зустріч"
        case .other: "Інше"
        }
    }

    var symbol: String {
        switch self {
        case .call: "phone.fill"
        case .message: "bubble.left.and.bubble.right.fill"
        case .meeting: "figure.2"
        case .other: "sparkles"
        }
    }

    var tint: Color {
        switch self {
        case .call: .green
        case .message: .blue
        case .meeting: .orange
        case .other: .purple
        }
    }
}

/// Готові варіанти частоти зв'язку.
enum FrequencyPreset: Int, CaseIterable, Identifiable, Sendable {
    case weekly = 7
    case biweekly = 14
    case monthly = 30
    case quarterly = 90

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .weekly: "Щотижня"
        case .biweekly: "Раз на 2 тижні"
        case .monthly: "Щомісяця"
        case .quarterly: "Раз на квартал"
        }
    }

    static func describe(days: Int?) -> String {
        guard let days, days > 0 else { return "Без нагадувань" }
        if let preset = FrequencyPreset(rawValue: days) { return preset.title }
        return "Кожні \(Plural.days(days))"
    }
}

enum Gender: String, CaseIterable, Identifiable, Sendable {
    case male, female, unspecified

    var id: String { rawValue }

    var title: String {
        switch self {
        case .male: "Чоловіча"
        case .female: "Жіноча"
        case .unspecified: "Не вказано"
        }
    }
}

/// Ким `relative` доводиться `person`.
enum FamilyRole: String, CaseIterable, Identifiable, Sendable {
    /// `other` — будь-який інший родич зі своєю назвою («Тітка», «Хрещений»).
    case parent, child, sibling, partner, other

    var id: String { rawValue }

    var inverse: FamilyRole {
        switch self {
        case .parent: .child
        case .child: .parent
        case .sibling: .sibling
        case .partner: .partner
        case .other: .other
        }
    }

    func label(for gender: Gender, partnerStatus: PartnerStatus?) -> String {
        switch self {
        case .parent:
            switch gender { case .male: "Тато"; case .female: "Мама"; case .unspecified: "Батько / мати" }
        case .child:
            switch gender { case .male: "Син"; case .female: "Донька"; case .unspecified: "Дитина" }
        case .sibling:
            switch gender { case .male: "Брат"; case .female: "Сестра"; case .unspecified: "Брат / сестра" }
        case .partner:
            (partnerStatus ?? .spouse).label(for: gender)
        case .other:
            switch gender { case .female: "Родичка"; case .male, .unspecified: "Родич" }
        }
    }
}

/// Тип стосунків для місця партнера в родинному дереві.
enum PartnerStatus: String, CaseIterable, Identifiable, Sendable {
    case spouse, dating, engaged, ex

    var id: String { rawValue }

    func label(for gender: Gender) -> String {
        switch (self, gender) {
        case (.spouse, .male): "Чоловік"
        case (.spouse, .female): "Дружина"
        case (.spouse, .unspecified): "Чоловік / дружина"
        case (.dating, .male): "Хлопець"
        case (.dating, .female): "Дівчина"
        case (.dating, .unspecified): "Партнер"
        case (.engaged, .male): "Наречений"
        case (.engaged, .female): "Наречена"
        case (.engaged, .unspecified): "Наречений / наречена"
        case (.ex, .male): "Колишній"
        case (.ex, .female): "Колишня"
        case (.ex, .unspecified): "Колишній партнер"
        }
    }
}

enum ImportantDateKind: String, CaseIterable, Identifiable, Sendable {
    case birthday, anniversary, nameDay, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .birthday: "День народження"
        case .anniversary: "Річниця"
        case .nameDay: "Іменини"
        case .custom: "Інша подія"
        }
    }

    var symbol: String {
        switch self {
        case .birthday: "birthday.cake.fill"
        case .anniversary: "heart.fill"
        case .nameDay: "star.fill"
        case .custom: "calendar"
        }
    }

    var tint: Color {
        switch self {
        case .birthday: .pink
        case .anniversary: .red
        case .nameDay: .yellow
        case .custom: .indigo
        }
    }
}
