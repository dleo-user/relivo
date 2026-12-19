import SwiftUI

enum InteractionKind: String, CaseIterable, Identifiable, Sendable {
    case call, message, meeting, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .call: L("Дзвінок")
        case .message: L("Повідомлення")
        case .meeting: L("Зустріч")
        case .other: L("Інше")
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
        case .weekly: L("Щотижня")
        case .biweekly: L("Раз на 2 тижні")
        case .monthly: L("Щомісяця")
        case .quarterly: L("Раз на квартал")
        }
    }

    static func describe(days: Int?) -> String {
        guard let days, days > 0 else { return L("Без нагадувань") }
        if let preset = FrequencyPreset(rawValue: days) { return preset.title }
        return L("Кожні %@", Plural.days(days))
    }
}

enum Gender: String, CaseIterable, Identifiable, Sendable {
    case male, female, unspecified

    var id: String { rawValue }

    var title: String {
        switch self {
        case .male: L("Чоловіча")
        case .female: L("Жіноча")
        case .unspecified: L("Не вказано")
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
            switch gender { case .male: L("Тато"); case .female: L("Мама"); case .unspecified: L("Батько / мати") }
        case .child:
            switch gender { case .male: L("Син"); case .female: L("Донька"); case .unspecified: L("Дитина") }
        case .sibling:
            switch gender { case .male: L("Брат"); case .female: L("Сестра"); case .unspecified: L("Брат / сестра") }
        case .partner:
            (partnerStatus ?? .spouse).label(for: gender)
        case .other:
            switch gender { case .female: L("Родичка"); case .male, .unspecified: L("Родич") }
        }
    }
}

/// Тип стосунків для місця партнера в родинному дереві.
enum PartnerStatus: String, CaseIterable, Identifiable, Sendable {
    case spouse, dating, engaged, ex

    var id: String { rawValue }

    func label(for gender: Gender) -> String {
        switch (self, gender) {
        case (.spouse, .male): L("Чоловік")
        case (.spouse, .female): L("Дружина")
        case (.spouse, .unspecified): L("Чоловік / дружина")
        case (.dating, .male): L("Хлопець")
        case (.dating, .female): L("Дівчина")
        case (.dating, .unspecified): L("Партнер")
        case (.engaged, .male): L("Наречений")
        case (.engaged, .female): L("Наречена")
        case (.engaged, .unspecified): L("Наречений / наречена")
        case (.ex, .male): L("Колишній")
        case (.ex, .female): L("Колишня")
        case (.ex, .unspecified): L("Колишній партнер")
        }
    }
}

enum ImportantDateKind: String, CaseIterable, Identifiable, Sendable {
    case birthday, anniversary, nameDay, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .birthday: L("День народження")
        case .anniversary: L("Річниця")
        case .nameDay: L("Іменини")
        case .custom: L("Інша подія")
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
