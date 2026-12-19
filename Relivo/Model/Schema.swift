import Foundation
import SwiftData

/// Версія 1 схеми даних Relivo.
///
/// Моделі живуть усередині `VersionedSchema`, щоб майбутні зміни структури
/// проходили через `RelivoMigrationPlan` і дані на телефоні не губилися.
enum RelivoSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Contact.self, Interaction.self, ContactTag.self, ImportantDate.self, FamilyLink.self, CustomField.self]
    }

    /// Людина. Повноцінний контакт (з історією й нагадуваннями) або простий запис
    /// для родинного дерева (`isFullContact == false`): ім'я, дата народження, нотатка.
    @Model
    final class Contact {
        var id: UUID = UUID()
        var firstName: String = ""
        var lastName: String = ""
        var nickname: String = ""
        @Attribute(.externalStorage) var photoData: Data? = nil
        var phone: String = ""
        var email: String = ""
        var telegram: String = ""
        var notes: String = ""
        var genderRaw: String = "unspecified"
        var isFullContact: Bool = true
        /// Власна частота зв'язку в днях. `nil` — береться з міток або не нагадувати.
        var frequencyDays: Int? = nil
        /// «Відкласти»: не показувати як термінове до цієї дати.
        var snoozedUntil: Date? = nil
        var notificationsEnabled: Bool = true
        var createdAt: Date = Date()

        @Relationship(deleteRule: .cascade, inverse: \Interaction.contact)
        var interactions: [Interaction] = []

        @Relationship(deleteRule: .nullify, inverse: \ContactTag.contacts)
        var tags: [ContactTag] = []

        @Relationship(deleteRule: .cascade, inverse: \ImportantDate.contact)
        var importantDates: [ImportantDate] = []

        @Relationship(deleteRule: .cascade, inverse: \CustomField.contact)
        var customFields: [CustomField] = []

        /// Зв'язки, де ця людина — `person` (тобто «мій родич …»).
        @Relationship(deleteRule: .cascade, inverse: \FamilyLink.person)
        var familyLinks: [FamilyLink] = []

        /// Зв'язки, де ця людина — `relative` (зворотний бік, рахується автоматично).
        @Relationship(deleteRule: .cascade, inverse: \FamilyLink.relative)
        var familyBacklinks: [FamilyLink] = []

        init(firstName: String = "", lastName: String = "", isFullContact: Bool = true) {
            self.firstName = firstName
            self.lastName = lastName
            self.isFullContact = isFullContact
        }
    }

    /// Запис про спілкування: дата, тип, коментар.
    @Model
    final class Interaction {
        var id: UUID = UUID()
        var date: Date = Date()
        var kindRaw: String = "message"
        var note: String = ""
        var contact: Contact? = nil

        init(date: Date = .now, kindRaw: String, note: String = "") {
            self.date = date
            self.kindRaw = kindRaw
            self.note = note
        }
    }

    /// Мітка з кольором і, за бажання, частотою зв'язку за замовчуванням.
    @Model
    final class ContactTag {
        var id: UUID = UUID()
        var name: String = ""
        var colorHex: String = "#4C1BF0"
        var defaultFrequencyDays: Int? = nil
        var sortOrder: Int = 0
        var createdAt: Date = Date()
        var contacts: [Contact] = []

        init(name: String, colorHex: String, defaultFrequencyDays: Int? = nil, sortOrder: Int = 0) {
            self.name = name
            self.colorHex = colorHex
            self.defaultFrequencyDays = defaultFrequencyDays
            self.sortOrder = sortOrder
        }
    }

    /// День народження, річниця, іменини або своя подія.
    @Model
    final class ImportantDate {
        var id: UUID = UUID()
        var kindRaw: String = "birthday"
        var title: String = ""
        var day: Int = 1
        var month: Int = 1
        /// `nil`, якщо рік невідомий.
        var year: Int? = nil
        var repeatsYearly: Bool = true
        var remindDaysBefore: Int = 1
        var contact: Contact? = nil

        init(kindRaw: String, title: String = "", day: Int, month: Int, year: Int?, repeatsYearly: Bool = true) {
            self.kindRaw = kindRaw
            self.title = title
            self.day = day
            self.month = month
            self.year = year
            self.repeatsYearly = repeatsYearly
        }
    }

    /// Родинний зв'язок: `relative` є `role` для `person`
    /// (наприклад, Оля — `partner` для Андрія). Зворотний бік обчислюється.
    @Model
    final class FamilyLink {
        var id: UUID = UUID()
        var roleRaw: String = "parent"
        var partnerStatusRaw: String? = nil
        var createdAt: Date = Date()
        var person: Contact? = nil
        var relative: Contact? = nil

        init(roleRaw: String, partnerStatusRaw: String? = nil) {
            self.roleRaw = roleRaw
            self.partnerStatusRaw = partnerStatusRaw
        }
    }

    /// Довільне поле картки («Місто», «Улюблені страви», «Viber»…).
    @Model
    final class CustomField {
        var id: UUID = UUID()
        var label: String = ""
        var value: String = ""
        var sortOrder: Int = 0
        var contact: Contact? = nil

        init(label: String, value: String, sortOrder: Int) {
            self.label = label
            self.value = value
            self.sortOrder = sortOrder
        }
    }
}


/// Версія 2: позначка демо-даних і проміжок дат для подій.
enum RelivoSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Contact.self, Interaction.self, ContactTag.self, ImportantDate.self, FamilyLink.self, CustomField.self]
    }

    /// Людина. Повноцінний контакт (з історією й нагадуваннями) або простий запис
    /// для родинного дерева (`isFullContact == false`): ім'я, дата народження, нотатка.
    @Model
    final class Contact {
        var id: UUID = UUID()
        var firstName: String = ""
        var lastName: String = ""
        var nickname: String = ""
        @Attribute(.externalStorage) var photoData: Data? = nil
        var phone: String = ""
        var email: String = ""
        var telegram: String = ""
        var notes: String = ""
        var genderRaw: String = "unspecified"
        var isFullContact: Bool = true
        /// Власна частота зв'язку в днях. `nil` — береться з міток або не нагадувати.
        var frequencyDays: Int? = nil
        /// «Відкласти»: не показувати як термінове до цієї дати.
        var snoozedUntil: Date? = nil
        var notificationsEnabled: Bool = true
        var createdAt: Date = Date()
        /// Запис із демо-даних: показується з позначкою [Demo] і прибирається одним тумблером.
        var isDemo: Bool = false

        @Relationship(deleteRule: .cascade, inverse: \Interaction.contact)
        var interactions: [Interaction] = []

        @Relationship(deleteRule: .nullify, inverse: \ContactTag.contacts)
        var tags: [ContactTag] = []

        @Relationship(deleteRule: .cascade, inverse: \ImportantDate.contact)
        var importantDates: [ImportantDate] = []

        @Relationship(deleteRule: .cascade, inverse: \CustomField.contact)
        var customFields: [CustomField] = []

        /// Зв'язки, де ця людина — `person` (тобто «мій родич …»).
        @Relationship(deleteRule: .cascade, inverse: \FamilyLink.person)
        var familyLinks: [FamilyLink] = []

        /// Зв'язки, де ця людина — `relative` (зворотний бік, рахується автоматично).
        @Relationship(deleteRule: .cascade, inverse: \FamilyLink.relative)
        var familyBacklinks: [FamilyLink] = []

        init(firstName: String = "", lastName: String = "", isFullContact: Bool = true) {
            self.firstName = firstName
            self.lastName = lastName
            self.isFullContact = isFullContact
        }
    }

    /// Запис про спілкування: дата, тип, коментар.
    @Model
    final class Interaction {
        var id: UUID = UUID()
        var date: Date = Date()
        var kindRaw: String = "message"
        var note: String = ""
        var contact: Contact? = nil

        init(date: Date = .now, kindRaw: String, note: String = "") {
            self.date = date
            self.kindRaw = kindRaw
            self.note = note
        }
    }

    /// Мітка з кольором і, за бажання, частотою зв'язку за замовчуванням.
    @Model
    final class ContactTag {
        var id: UUID = UUID()
        var name: String = ""
        var colorHex: String = "#4C1BF0"
        var defaultFrequencyDays: Int? = nil
        var sortOrder: Int = 0
        var createdAt: Date = Date()
        var isDemo: Bool = false
        var contacts: [Contact] = []

        init(name: String, colorHex: String, defaultFrequencyDays: Int? = nil, sortOrder: Int = 0) {
            self.name = name
            self.colorHex = colorHex
            self.defaultFrequencyDays = defaultFrequencyDays
            self.sortOrder = sortOrder
        }
    }

    /// День народження, річниця, іменини або своя подія.
    @Model
    final class ImportantDate {
        var id: UUID = UUID()
        var kindRaw: String = "birthday"
        var title: String = ""
        var day: Int = 1
        var month: Int = 1
        /// `nil`, якщо рік невідомий.
        var year: Int? = nil
        var repeatsYearly: Bool = true
        var remindDaysBefore: Int = 1
        /// Скільки днів триває подія (1 — один день, більше — проміжок дат).
        var durationDays: Int = 1
        var contact: Contact? = nil

        init(kindRaw: String, title: String = "", day: Int, month: Int, year: Int?, repeatsYearly: Bool = true) {
            self.kindRaw = kindRaw
            self.title = title
            self.day = day
            self.month = month
            self.year = year
            self.repeatsYearly = repeatsYearly
        }
    }

    /// Родинний зв'язок: `relative` є `role` для `person`
    /// (наприклад, Оля — `partner` для Андрія). Зворотний бік обчислюється.
    @Model
    final class FamilyLink {
        var id: UUID = UUID()
        var roleRaw: String = "parent"
        var partnerStatusRaw: String? = nil
        var createdAt: Date = Date()
        var person: Contact? = nil
        var relative: Contact? = nil

        init(roleRaw: String, partnerStatusRaw: String? = nil) {
            self.roleRaw = roleRaw
            self.partnerStatusRaw = partnerStatusRaw
        }
    }

    /// Довільне поле картки («Місто», «Улюблені страви», «Viber»…).
    @Model
    final class CustomField {
        var id: UUID = UUID()
        var label: String = ""
        var value: String = ""
        var sortOrder: Int = 0
        var contact: Contact? = nil

        init(label: String, value: String, sortOrder: Int) {
            self.label = label
            self.value = value
            self.sortOrder = sortOrder
        }
    }
}

/// Версія 3: кілька месенджерів у контакті (WhatsApp, Viber) і головний з них.
enum RelivoSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [Contact.self, Interaction.self, ContactTag.self, ImportantDate.self, FamilyLink.self, CustomField.self]
    }

    /// Людина. Повноцінний контакт (з історією й нагадуваннями) або простий запис
    /// для родинного дерева (`isFullContact == false`): ім'я, дата народження, нотатка.
    @Model
    final class Contact {
        var id: UUID = UUID()
        var firstName: String = ""
        var lastName: String = ""
        var nickname: String = ""
        @Attribute(.externalStorage) var photoData: Data? = nil
        var phone: String = ""
        var email: String = ""
        var telegram: String = ""
        /// Номер для WhatsApp (порожньо — немає).
        var whatsapp: String = ""
        /// Номер для Viber (порожньо — немає).
        var viber: String = ""
        /// Порядок, у якому додавали месенджери («telegram,whatsapp»): перший — головний за замовчуванням.
        var messengerOrderRaw: String = ""
        /// Головний месенджер, обраний вручну (порожньо — перший доданий).
        var primaryMessengerRaw: String = ""
        var notes: String = ""
        var genderRaw: String = "unspecified"
        var isFullContact: Bool = true
        /// Власна частота зв'язку в днях. `nil` — береться з міток або не нагадувати.
        var frequencyDays: Int? = nil
        /// «Відкласти»: не показувати як термінове до цієї дати.
        var snoozedUntil: Date? = nil
        var notificationsEnabled: Bool = true
        var createdAt: Date = Date()
        /// Запис із демо-даних: показується з позначкою [Demo] і прибирається одним тумблером.
        var isDemo: Bool = false

        @Relationship(deleteRule: .cascade, inverse: \Interaction.contact)
        var interactions: [Interaction] = []

        @Relationship(deleteRule: .nullify, inverse: \ContactTag.contacts)
        var tags: [ContactTag] = []

        @Relationship(deleteRule: .cascade, inverse: \ImportantDate.contact)
        var importantDates: [ImportantDate] = []

        @Relationship(deleteRule: .cascade, inverse: \CustomField.contact)
        var customFields: [CustomField] = []

        /// Зв'язки, де ця людина — `person` (тобто «мій родич …»).
        @Relationship(deleteRule: .cascade, inverse: \FamilyLink.person)
        var familyLinks: [FamilyLink] = []

        /// Зв'язки, де ця людина — `relative` (зворотний бік, рахується автоматично).
        @Relationship(deleteRule: .cascade, inverse: \FamilyLink.relative)
        var familyBacklinks: [FamilyLink] = []

        init(firstName: String = "", lastName: String = "", isFullContact: Bool = true) {
            self.firstName = firstName
            self.lastName = lastName
            self.isFullContact = isFullContact
        }
    }

    /// Запис про спілкування: дата, тип, коментар.
    @Model
    final class Interaction {
        var id: UUID = UUID()
        var date: Date = Date()
        var kindRaw: String = "message"
        var note: String = ""
        var contact: Contact? = nil

        init(date: Date = .now, kindRaw: String, note: String = "") {
            self.date = date
            self.kindRaw = kindRaw
            self.note = note
        }
    }

    /// Мітка з кольором і, за бажання, частотою зв'язку за замовчуванням.
    @Model
    final class ContactTag {
        var id: UUID = UUID()
        var name: String = ""
        var colorHex: String = "#4C1BF0"
        var defaultFrequencyDays: Int? = nil
        var sortOrder: Int = 0
        var createdAt: Date = Date()
        var isDemo: Bool = false
        var contacts: [Contact] = []

        init(name: String, colorHex: String, defaultFrequencyDays: Int? = nil, sortOrder: Int = 0) {
            self.name = name
            self.colorHex = colorHex
            self.defaultFrequencyDays = defaultFrequencyDays
            self.sortOrder = sortOrder
        }
    }

    /// День народження, річниця, іменини або своя подія.
    @Model
    final class ImportantDate {
        var id: UUID = UUID()
        var kindRaw: String = "birthday"
        var title: String = ""
        var day: Int = 1
        var month: Int = 1
        /// `nil`, якщо рік невідомий.
        var year: Int? = nil
        var repeatsYearly: Bool = true
        var remindDaysBefore: Int = 1
        /// Скільки днів триває подія (1 — один день, більше — проміжок дат).
        var durationDays: Int = 1
        var contact: Contact? = nil

        init(kindRaw: String, title: String = "", day: Int, month: Int, year: Int?, repeatsYearly: Bool = true) {
            self.kindRaw = kindRaw
            self.title = title
            self.day = day
            self.month = month
            self.year = year
            self.repeatsYearly = repeatsYearly
        }
    }

    /// Родинний зв'язок: `relative` є `role` для `person`
    /// (наприклад, Оля — `partner` для Андрія). Зворотний бік обчислюється.
    @Model
    final class FamilyLink {
        var id: UUID = UUID()
        var roleRaw: String = "parent"
        var partnerStatusRaw: String? = nil
        var createdAt: Date = Date()
        var person: Contact? = nil
        var relative: Contact? = nil

        init(roleRaw: String, partnerStatusRaw: String? = nil) {
            self.roleRaw = roleRaw
            self.partnerStatusRaw = partnerStatusRaw
        }
    }

    /// Довільне поле картки («Місто», «Улюблені страви», «Viber»…).
    @Model
    final class CustomField {
        var id: UUID = UUID()
        var label: String = ""
        var value: String = ""
        var sortOrder: Int = 0
        var contact: Contact? = nil

        init(label: String, value: String, sortOrder: Int) {
            self.label = label
            self.value = value
            self.sortOrder = sortOrder
        }
    }
}

typealias Contact = RelivoSchemaV3.Contact
typealias Interaction = RelivoSchemaV3.Interaction
typealias ContactTag = RelivoSchemaV3.ContactTag
typealias ImportantDate = RelivoSchemaV3.ImportantDate
typealias FamilyLink = RelivoSchemaV3.FamilyLink
typealias CustomField = RelivoSchemaV3.CustomField

/// Нові версії схеми додаються сюди разом з етапами міграції.
enum RelivoMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [RelivoSchemaV1.self, RelivoSchemaV2.self, RelivoSchemaV3.self] }
    /// Нові поля мають значення за замовчуванням, тож вистачає легкої міграції.
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: RelivoSchemaV1.self, toVersion: RelivoSchemaV2.self),
            .lightweight(fromVersion: RelivoSchemaV2.self, toVersion: RelivoSchemaV3.self),
        ]
    }
}
