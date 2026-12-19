import Foundation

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

/// Спільна папка застосунку й віджета.
enum SharedStore {
    static let fallbackGroup = "group.com.dleo.relivo"
    private static let fileName = "widget-snapshot.json"

    /// Ідентифікатор групи. Під час встановлення через Sideloadly група може
    /// отримати інше ім'я, тож спершу беремо її з профілю, вбудованого в застосунок.
    static let groupID: String = provisionedGroup() ?? fallbackGroup

    static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent(fileName)
    }

    static func read() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let url = fileURL else { return false }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(snapshot) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    /// Читає групу застосунків з `embedded.mobileprovision` (є лише в підписаній збірці).
    private static func provisionedGroup() -> String? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        // Профіль — це підписаний CMS-контейнер, усередині якого звичайний plist.
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else { return nil }
        return groups.first { $0.contains("relivo") } ?? groups.first
    }
}
