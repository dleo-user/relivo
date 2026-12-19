import Foundation
import SwiftData
import UniformTypeIdentifiers

/// Резервна копія всіх даних Relivo в одному JSON-файлі.
///
/// Записи зберігаються зі своїми `id`, тож той самий файл можна імпортувати
/// повторно: при об'єднанні вже наявні записи не дублюються.
enum Backup {
    static let format = "relivo-backup"
    static let currentVersion = 1

    // MARK: - Формат файлу

    struct File: Codable {
        var format: String
        var version: Int
        var exportedAt: Date
        var appVersion: String
        var tags: [TagDTO]
        var contacts: [ContactDTO]
        var familyLinks: [FamilyLinkDTO]
    }

    struct TagDTO: Codable {
        var id: UUID
        var name: String
        var colorHex: String
        var defaultFrequencyDays: Int?
        var sortOrder: Int
        var createdAt: Date
        var isDemo: Bool
    }

    struct ContactDTO: Codable {
        var id: UUID
        var firstName: String
        var lastName: String
        var nickname: String
        /// Фото у base64 (стандартне кодування `Data` у JSON).
        var photo: Data?
        var phone: String
        var email: String
        var telegram: String
        /// Необов'язкові: у копіях до 0.8.0 їх немає.
        var whatsapp: String?
        var viber: String?
        var messengerOrder: String?
        var primaryMessenger: String?
        var notes: String
        var gender: String
        var isFullContact: Bool
        var frequencyDays: Int?
        var snoozedUntil: Date?
        var notificationsEnabled: Bool
        var createdAt: Date
        var isDemo: Bool
        var tagIDs: [UUID]
        var interactions: [InteractionDTO]
        var importantDates: [ImportantDateDTO]
        var customFields: [CustomFieldDTO]
    }

    struct InteractionDTO: Codable {
        var id: UUID
        var date: Date
        var kind: String
        var note: String
    }

    struct ImportantDateDTO: Codable {
        var id: UUID
        var kind: String
        var title: String
        var day: Int
        var month: Int
        var year: Int?
        var repeatsYearly: Bool
        var remindDaysBefore: Int
        var durationDays: Int
    }

    struct CustomFieldDTO: Codable {
        var id: UUID
        var label: String
        var value: String
        var sortOrder: Int
    }

    struct FamilyLinkDTO: Codable {
        var id: UUID
        var role: String
        var partnerStatus: String?
        var createdAt: Date
        var personID: UUID
        var relativeID: UUID
    }

    /// Короткий підсумок для діалогу підтвердження й повідомлення про результат.
    struct Summary {
        var contacts = 0
        var interactions = 0
        var tags = 0
        var dates = 0
        var familyLinks = 0

        var text: String {
            var parts = [L("людей: %lld", contacts), L("записів історії: %lld", interactions), L("міток: %lld", tags), L("дат: %lld", dates)]
            if familyLinks > 0 { parts.append(L("родинних зв'язків: %lld", familyLinks)) }
            return parts.joined(separator: ", ")
        }
    }

    enum Mode {
        /// Додати записи з файлу, яких ще немає на телефоні.
        case merge
        /// Видалити все з телефону й відновити з файлу.
        case replace
    }

    enum BackupError: LocalizedError {
        case notRelivo
        case newerVersion(Int)

        var errorDescription: String? {
            switch self {
            case .notRelivo: L("Це не файл резервної копії Relivo.")
            case .newerVersion(let v): L("Файл створено новішою версією Relivo (формат %lld). Оновіть застосунок і спробуйте ще раз.", v)
            }
        }
    }

    // MARK: - Експорт

    @MainActor
    static func makeFile(from context: ModelContext, appVersion: String) throws -> File {
        let tags = try context.fetch(FetchDescriptor<ContactTag>(sortBy: [SortDescriptor(\.sortOrder)]))
        let contacts = try context.fetch(FetchDescriptor<Contact>(sortBy: [SortDescriptor(\.createdAt)]))
        let links = try context.fetch(FetchDescriptor<FamilyLink>(sortBy: [SortDescriptor(\.createdAt)]))

        return File(
            format: format,
            version: currentVersion,
            exportedAt: .now,
            appVersion: appVersion,
            tags: tags.map {
                TagDTO(id: $0.id, name: $0.name, colorHex: $0.colorHex, defaultFrequencyDays: $0.defaultFrequencyDays,
                       sortOrder: $0.sortOrder, createdAt: $0.createdAt, isDemo: $0.isDemo)
            },
            contacts: contacts.map { c in
                ContactDTO(
                    id: c.id, firstName: c.firstName, lastName: c.lastName, nickname: c.nickname,
                    photo: c.photoData, phone: c.phone, email: c.email, telegram: c.telegram,
                    whatsapp: c.whatsapp, viber: c.viber, messengerOrder: c.messengerOrderRaw,
                    primaryMessenger: c.primaryMessengerRaw, notes: c.notes,
                    gender: c.genderRaw, isFullContact: c.isFullContact, frequencyDays: c.frequencyDays,
                    snoozedUntil: c.snoozedUntil, notificationsEnabled: c.notificationsEnabled,
                    createdAt: c.createdAt, isDemo: c.isDemo,
                    tagIDs: c.tags.map(\.id),
                    interactions: c.interactions.sorted { $0.date < $1.date }.map {
                        InteractionDTO(id: $0.id, date: $0.date, kind: $0.kindRaw, note: $0.note)
                    },
                    importantDates: c.importantDates.map {
                        ImportantDateDTO(id: $0.id, kind: $0.kindRaw, title: $0.title, day: $0.day, month: $0.month,
                                         year: $0.year, repeatsYearly: $0.repeatsYearly,
                                         remindDaysBefore: $0.remindDaysBefore, durationDays: $0.durationDays)
                    },
                    customFields: c.customFields.sorted { $0.sortOrder < $1.sortOrder }.map {
                        CustomFieldDTO(id: $0.id, label: $0.label, value: $0.value, sortOrder: $0.sortOrder)
                    }
                )
            },
            familyLinks: links.compactMap { link in
                guard let person = link.person, let relative = link.relative else { return nil }
                return FamilyLinkDTO(id: link.id, role: link.roleRaw, partnerStatus: link.partnerStatusRaw,
                                     createdAt: link.createdAt, personID: person.id, relativeID: relative.id)
            }
        )
    }

    static func encode(_ file: File) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(file)
    }

    /// Пише копію у тимчасову папку й повертає адресу файлу для «Поділитися».
    @MainActor
    static func exportToTemporaryFile(from context: ModelContext, appVersion: String) throws -> URL {
        let data = try encode(makeFile(from: context, appVersion: appVersion))
        let stamp = Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("RelivoBackup", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Relivo-\(stamp).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: - Імпорт

    static func decode(_ data: Data) throws -> File {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file: File
        do {
            file = try decoder.decode(File.self, from: data)
        } catch {
            throw BackupError.notRelivo
        }
        guard file.format == format else { throw BackupError.notRelivo }
        guard file.version <= currentVersion else { throw BackupError.newerVersion(file.version) }
        return file
    }

    static func read(from url: URL) throws -> File {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try decode(Data(contentsOf: url))
    }

    static func summary(of file: File) -> Summary {
        Summary(
            contacts: file.contacts.count,
            interactions: file.contacts.reduce(0) { $0 + $1.interactions.count },
            tags: file.tags.count,
            dates: file.contacts.reduce(0) { $0 + $1.importantDates.count },
            familyLinks: file.familyLinks.count
        )
    }

    /// Застосовує копію. Повертає, скільки записів додано.
    @MainActor
    @discardableResult
    static func apply(_ file: File, mode: Mode, to context: ModelContext) throws -> Summary {
        if mode == .replace {
            try deleteEverything(in: context)
        }

        var added = Summary()

        // Мітки: збіг за id, а при об'єднанні ще й за назвою, щоб не було двох «Родина».
        var tagsByID: [UUID: ContactTag] = [:]
        var tagsByName: [String: ContactTag] = [:]
        for tag in try context.fetch(FetchDescriptor<ContactTag>()) {
            tagsByID[tag.id] = tag
            tagsByName[tag.name.lowercased()] = tag
        }
        var tagMap: [UUID: ContactTag] = [:]
        for dto in file.tags {
            if let existing = tagsByID[dto.id] ?? tagsByName[dto.name.lowercased()] {
                tagMap[dto.id] = existing
                continue
            }
            let tag = ContactTag(name: dto.name, colorHex: dto.colorHex, defaultFrequencyDays: dto.defaultFrequencyDays, sortOrder: dto.sortOrder)
            tag.id = dto.id
            tag.createdAt = dto.createdAt
            tag.isDemo = dto.isDemo
            context.insert(tag)
            tagMap[dto.id] = tag
            tagsByName[dto.name.lowercased()] = tag
            added.tags += 1
        }

        // Люди. Наявних (той самий id) не змінюємо, лише доповнюємо тим, чого бракує.
        var contactsByID: [UUID: Contact] = [:]
        for contact in try context.fetch(FetchDescriptor<Contact>()) { contactsByID[contact.id] = contact }

        for dto in file.contacts {
            let contact: Contact
            if let existing = contactsByID[dto.id] {
                contact = existing
                if contact.photoData == nil, let photo = dto.photo { contact.photoData = photo }
            } else {
                contact = Contact(firstName: dto.firstName, lastName: dto.lastName, isFullContact: dto.isFullContact)
                contact.id = dto.id
                contact.nickname = dto.nickname
                contact.photoData = dto.photo
                contact.phone = dto.phone
                contact.email = dto.email
                contact.telegram = dto.telegram
                contact.whatsapp = dto.whatsapp ?? ""
                contact.viber = dto.viber ?? ""
                contact.messengerOrderRaw = dto.messengerOrder ?? ""
                contact.primaryMessengerRaw = dto.primaryMessenger ?? ""
                contact.notes = dto.notes
                contact.genderRaw = dto.gender
                contact.frequencyDays = dto.frequencyDays
                contact.snoozedUntil = dto.snoozedUntil
                contact.notificationsEnabled = dto.notificationsEnabled
                contact.createdAt = dto.createdAt
                contact.isDemo = dto.isDemo
                context.insert(contact)
                contactsByID[dto.id] = contact
                added.contacts += 1
            }

            let haveTags = Set(contact.tags.map(\.id))
            let newTags = dto.tagIDs.compactMap { tagMap[$0] }.filter { !haveTags.contains($0.id) }
            if !newTags.isEmpty { contact.tags.append(contentsOf: newTags) }

            let haveInteractions = Set(contact.interactions.map(\.id))
            for item in dto.interactions where !haveInteractions.contains(item.id) {
                let interaction = Interaction(date: item.date, kindRaw: item.kind, note: item.note)
                interaction.id = item.id
                context.insert(interaction)
                interaction.contact = contact
                added.interactions += 1
            }

            let haveDates = Set(contact.importantDates.map(\.id))
            for item in dto.importantDates where !haveDates.contains(item.id) {
                let date = ImportantDate(kindRaw: item.kind, title: item.title, day: item.day, month: item.month,
                                         year: item.year, repeatsYearly: item.repeatsYearly)
                date.id = item.id
                date.remindDaysBefore = item.remindDaysBefore
                date.durationDays = max(1, item.durationDays)
                context.insert(date)
                date.contact = contact
                added.dates += 1
            }

            let haveFields = Set(contact.customFields.map(\.id))
            for item in dto.customFields where !haveFields.contains(item.id) {
                let field = CustomField(label: item.label, value: item.value, sortOrder: item.sortOrder)
                field.id = item.id
                context.insert(field)
                field.contact = contact
            }
        }

        // Родинні зв'язки — після всіх людей, щоб обидва кінці вже існували.
        var haveLinks = Set(try context.fetch(FetchDescriptor<FamilyLink>()).map(\.id))
        for dto in file.familyLinks where !haveLinks.contains(dto.id) {
            guard let person = contactsByID[dto.personID], let relative = contactsByID[dto.relativeID], person !== relative else { continue }
            let link = FamilyLink(roleRaw: dto.role, partnerStatusRaw: dto.partnerStatus)
            link.id = dto.id
            link.createdAt = dto.createdAt
            context.insert(link)
            link.person = person
            link.relative = relative
            haveLinks.insert(dto.id)
            added.familyLinks += 1
        }

        try context.save()
        return added
    }

    @MainActor
    private static func deleteEverything(in context: ModelContext) throws {
        try context.fetch(FetchDescriptor<FamilyLink>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<Interaction>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<ImportantDate>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<CustomField>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<Contact>()).forEach { context.delete($0) }
        try context.fetch(FetchDescriptor<ContactTag>()).forEach { context.delete($0) }
        try context.save()
    }
}
