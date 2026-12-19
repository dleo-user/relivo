import Foundation
import Security

/// Короткий зліпок даних для віджета. Застосунок пише його у спільну папку
/// групи застосунків, віджет лише читає (без доступу до бази SwiftData).
struct WidgetSnapshot: Codable, Sendable {
    struct Person: Codable, Identifiable, Sendable {
        var id: UUID
        var name: String
        var initials: String
        /// День, коли варто зв'язатися.
        var dueDate: Date
        /// Номер пари кольорів аватарки.
        var colorIndex: Int
    }

    struct Event: Codable, Identifiable, Sendable {
        var id: UUID
        var title: String
        var person: String
        /// Початок найближчої події.
        var date: Date
        var symbol: String
    }

    var generatedAt: Date
    /// Кому час написати: прострочені, сьогодні й найближчі, найтерміновіші спершу.
    var people: [Person]
    /// Найближчі важливі дати.
    var events: [Event]
    /// Чи є в застосунку хоч один контакт (щоб показати підказку для порожнього віджета).
    var hasContacts: Bool

    static let empty = WidgetSnapshot(generatedAt: .distantPast, people: [], events: [], hasContacts: false)
}

/// Передача зліпка від застосунку до віджета.
///
/// Два канали, бо встановлення через Sideloadly з безкоштовним Apple ID
/// не завжди дає спільну групу застосунків:
/// 1. файл у папці групи застосунків;
/// 2. запис у спільному Keychain команди (профіль безкоштовного акаунта дозволяє `TEAMID.*`).
enum SharedStore {
    static let fallbackGroup = "group.com.dleo.relivo"
    private static let fileName = "widget-snapshot.json"
    private static let keychainService = "com.dleo.relivo.widget"
    private static let keychainAccount = "snapshot"

    /// Права з профілю, вбудованого в підписаний застосунок або віджет.
    nonisolated(unsafe) private static let profileEntitlements: [String: Any] = loadProfileEntitlements()

    /// Ідентифікатор групи. Під час встановлення через Sideloadly група може
    /// отримати інше ім'я, тож спершу беремо її з профілю.
    static let groupID: String = {
        let groups = profileEntitlements["com.apple.security.application-groups"] as? [String] ?? []
        return groups.first { $0.contains("relivo") } ?? groups.first ?? fallbackGroup
    }()

    /// Спільна група Keychain, якщо профіль дозволяє будь-яку групу команди (`TEAMID.*`).
    static let keychainGroup: String? = {
        let groups = profileEntitlements["keychain-access-groups"] as? [String] ?? []
        guard let wildcard = groups.first(where: { $0.hasSuffix(".*") }) else { return nil }
        return String(wildcard.dropLast(1)) + "relivo.shared"
    }()

    static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent(fileName)
    }

    // MARK: Читання й запис

    static func read() -> WidgetSnapshot? {
        let candidates = [readFile(), readKeychain()].compactMap { $0 }
        return candidates.max { $0.generatedAt < $1.generatedAt }
    }

    /// Пише зліпок усіма доступними каналами. Повертає, чи вдалося хоч одним.
    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let data = encode(snapshot) else { return false }
        let file = writeFile(data)
        let status = writeKeychain(data)
        let keychain = status == errSecSuccess
        lastWrite = WriteStatus(file: file, keychain: keychain, keychainStatus: status)
        return file || keychain
    }

    struct WriteStatus: Sendable {
        var file: Bool
        var keychain: Bool
        var keychainStatus: OSStatus = 0
    }

    /// Результат останнього запису (для перевірки в Налаштуваннях).
    nonisolated(unsafe) static var lastWrite: WriteStatus?

    // MARK: Файл у групі застосунків

    private static func readFile() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    private static func writeFile(_ data: Data) -> Bool {
        guard let url = fileURL else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    // MARK: Keychain

    /// Без явної групи: Sideloadly з безкоштовним Apple ID підписує і застосунок,
    /// і віджет з однаковим правом `TEAMID.*` (буквально), і саме воно стає групою
    /// за замовчуванням. Тож запис без групи потрапляє в `TEAMID.*`, а читання
    /// без групи шукає в усіх групах віджета, серед яких та сама `TEAMID.*`.
    private static func keychainQuery() -> [String: Any]? {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
    }

    /// Код останнього читання Keychain (0 — успіх), щоб віджет міг показати причину.
    nonisolated(unsafe) static var lastReadStatus: OSStatus?

    private static func readKeychain() -> WidgetSnapshot? {
        guard var query = keychainQuery() else { return nil }
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        lastReadStatus = status
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return decode(data)
    }

    private static func writeKeychain(_ data: Data) -> OSStatus {
        guard let query = keychainQuery() else { return errSecParam }
        let update: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        var add = query
        add[kSecValueData as String] = data
        // Віджет читає й тоді, коли телефон заблоковано (після першого розблокування).
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(add as CFDictionary, nil)
    }

    /// Група Keychain, яку система дає за замовчуванням (перша з прав підпису).
    static var defaultKeychainGroup: String {
        let probe: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: "probe",
        ]
        SecItemDelete(probe as CFDictionary)
        var add = probe
        add[kSecValueData as String] = Data()
        add[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemAdd(add as CFDictionary, &result)
        SecItemDelete(probe as CFDictionary)
        guard status == errSecSuccess, let attributes = result as? [String: Any] else { return "error \(status)" }
        return attributes[kSecAttrAccessGroup as String] as? String ?? "?"
    }

    // MARK: Допоміжне

    private static func encode(_ snapshot: WidgetSnapshot) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try? encoder.encode(snapshot)
    }

    private static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    /// Читає права з `embedded.mobileprovision` (є лише в підписаній збірці).
    private static func loadProfileEntitlements() -> [String: Any] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [:] }
        // Профіль — це підписаний CMS-контейнер, усередині якого звичайний plist.
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return [:] }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [:] }
        return entitlements
    }

    /// Короткий опис стану для Налаштувань: що є в профілі й що спрацювало.
    static var diagnostics: String {
        let groups = profileEntitlements["com.apple.security.application-groups"] as? [String] ?? []
        let keychainGroups = profileEntitlements["keychain-access-groups"] as? [String] ?? []
        var lines = [
            "group: \(groupID) \(groups.isEmpty ? "(not in profile)" : "")",
            "group folder: \(fileURL == nil ? "no" : "yes")",
            "keychain: \(keychainGroup ?? "-") \(keychainGroups.joined(separator: ", "))",
        ]
        if let lastWrite {
            lines.append("last write: file \(lastWrite.file ? "ok" : "no"), keychain \(lastWrite.keychain ? "ok" : "no (\(lastWrite.keychainStatus))")")
        }
        lines.append("default keychain: \(defaultKeychainGroup)")
        return lines.joined(separator: "\n")
    }
}
