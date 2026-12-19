import Foundation
import SwiftData
import UserNotifications

/// Налаштування сповіщень (UserDefaults, ті самі ключі використовує екран налаштувань).
enum NotifyPrefs {
    static let enabledKey = "notify.enabled"
    static let minutesKey = "notify.minutes"
    static let dueKey = "notify.due"
    static let datesKey = "notify.dates"
    static let daysBeforeKey = "notify.daysBefore"
    static let scheduledIDsKey = "notify.scheduledIDs"

    struct Values {
        var enabled = true
        /// Час доставки: хвилини від півночі (600 = 10:00).
        var minutes = 600
        var due = true
        var dates = true
        var daysBefore = 1
    }

    static func registerDefaults() {
        let d = Values()
        UserDefaults.standard.register(defaults: [
            enabledKey: d.enabled,
            minutesKey: d.minutes,
            dueKey: d.due,
            datesKey: d.dates,
            daysBeforeKey: d.daysBefore,
        ])
    }

    static var current: Values {
        let defaults = UserDefaults.standard
        return Values(
            enabled: defaults.bool(forKey: enabledKey),
            minutes: defaults.integer(forKey: minutesKey),
            due: defaults.bool(forKey: dueKey),
            dates: defaults.bool(forKey: datesKey),
            daysBefore: defaults.integer(forKey: daysBeforeKey)
        )
    }
}

/// Одне заплановане сповіщення.
struct PlannedNotification {
    let id: String
    let fire: Date
    let title: String
    let body: String
}

/// Обчислює, які сповіщення поставити, з даних SwiftData. Без побічних ефектів.
enum NotificationPlanner {
    /// На скільки днів уперед ставити щоденні нагадування «кому написати».
    static let dueHorizonDays = 14
    /// На скільки днів уперед дивитися важливі дати.
    static let datesHorizonDays = 60
    /// iOS тримає не більше 64 запланованих сповіщень на застосунок.
    static let limit = 60

    static func plan(contacts: [Contact], now: Date, prefs: NotifyPrefs.Values, calendar: Calendar = .current) -> [PlannedNotification] {
        var result: [PlannedNotification] = []
        let today = calendar.startOfDay(for: now)

        func fireDate(on day: Date) -> Date? {
            calendar.date(bySettingHour: prefs.minutes / 60, minute: prefs.minutes % 60, second: 0, of: day)
        }

        func stamp(_ date: Date) -> String {
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04ld%02ld%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }

        if prefs.due {
            let dues: [(contact: Contact, due: Date)] = contacts
                .filter { $0.isFullContact && $0.notificationsEnabled }
                .compactMap { contact in contact.dueDate(calendar: calendar).map { (contact: contact, due: $0) } }
                .sorted { $0.due < $1.due }

            for offset in 0..<dueHorizonDays {
                guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                      let tomorrow = calendar.date(byAdding: .day, value: 1, to: day),
                      let fire = fireDate(on: day), fire > now else { continue }
                let todayNames = dues.filter { $0.due <= day }.map(\.contact.displayName)
                let tomorrowNames = dues.filter { calendar.isDate($0.due, inSameDayAs: tomorrow) }.map(\.contact.displayName)
                guard !todayNames.isEmpty || !tomorrowNames.isEmpty else { continue }

                var lines: [String] = []
                if !todayNames.isEmpty { lines.append(L("Сьогодні: %@.", Self.names(todayNames))) }
                if !tomorrowNames.isEmpty { lines.append(L("Завтра: %@.", Self.names(tomorrowNames))) }
                result.append(PlannedNotification(
                    id: "due-\(stamp(day))",
                    fire: fire,
                    title: todayNames.isEmpty ? L("Завтра варто зв'язатися") : L("Час написати 💬"),
                    body: lines.joined(separator: " ")
                ))
            }
        }

        if prefs.dates {
            let dates = contacts.flatMap(\.importantDates)
            let events = UpcomingEvents.items(from: dates, now: now, window: datesHorizonDays, notifiableOnly: true, calendar: calendar)
            for event in events {
                let offsets = prefs.daysBefore > 0 ? [0, prefs.daysBefore] : [0]
                for daysBefore in offsets {
                    guard let day = calendar.date(byAdding: .day, value: -daysBefore, to: event.on),
                          let fire = fireDate(on: day), fire > now else { continue }

                    var lines: [String] = []
                    if event.relationLabel != nil { lines.append(L("Родина: %@.", event.contact.displayName)) }
                    let when = daysBefore == 0 ? L("Сьогодні") : RelativeDay.phrase(daysBefore).capitalizedFirst
                    var whenLine = "\(when), \(event.date.dateText(from: event.on, calendar: calendar))"
                    if event.date.kind == .birthday, let age = event.date.turningAge(on: event.on) {
                        whenLine += ", " + L("виповнюється %@", Plural.years(age))
                    }
                    lines.append(whenLine + ".")

                    let emoji = event.date.kind == .birthday ? "🎂" : "🗓️"
                    result.append(PlannedNotification(
                        id: "date-\(event.date.id.uuidString)-\(daysBefore)-\(stamp(event.on))",
                        fire: fire,
                        title: "\(emoji) \(event.date.displayTitle): \(event.ownerTitle)",
                        body: lines.joined(separator: " ")
                    ))
                }
            }
        }

        return Array(result.sorted { $0.fire < $1.fire }.prefix(limit))
    }

    /// «Андрій, Оля, Ігор і ще 2»
    static func names(_ list: [String]) -> String {
        guard list.count > 3 else { return list.joined(separator: ", ") }
        return list.prefix(3).joined(separator: ", ") + " " + L("і ще %lld", list.count - 3)
    }
}

/// Ставить і оновлює локальні сповіщення.
@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()

    private var pending: Task<Void, Never>?
    private let foregroundDelegate = ForegroundNotificationDelegate()

    private init() {}

    func configure() {
        UNUserNotificationCenter.current().delegate = foregroundDelegate
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Перераховує сповіщення (з невеликою затримкою, щоб злити кілька змін в одну).
    func scheduleRefresh(container: ModelContainer, delay: Duration = .milliseconds(800)) {
        pending?.cancel()
        pending = Task {
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled else { return }
            WidgetSync.update(context: container.mainContext)
            await refresh(context: container.mainContext)
        }
    }

    private func refresh(context: ModelContext) async {
        let defaults = UserDefaults.standard
        let previous = defaults.stringArray(forKey: NotifyPrefs.scheduledIDsKey) ?? []
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: previous)
        defaults.set([String](), forKey: NotifyPrefs.scheduledIDsKey)

        let prefs = NotifyPrefs.current
        guard prefs.enabled, prefs.due || prefs.dates else { return }
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        guard !Task.isCancelled else { return }

        let contacts = (try? context.fetch(FetchDescriptor<Contact>())) ?? []
        let plan = NotificationPlanner.plan(contacts: contacts, now: .now, prefs: prefs)
        let calendar = Calendar.current
        var scheduled: [String] = []
        for item in plan {
            guard !Task.isCancelled else { break }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: item.fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
            do {
                try await UNUserNotificationCenter.current().add(request)
                scheduled.append(item.id)
            } catch {
                continue
            }
        }
        let alreadySaved = defaults.stringArray(forKey: NotifyPrefs.scheduledIDsKey) ?? []
        defaults.set(alreadySaved + scheduled, forKey: NotifyPrefs.scheduledIDsKey)
    }

    /// Тестове сповіщення за кілька секунд.
    func sendTest() async {
        let content = UNMutableNotificationContent()
        content.title = "Relivo"
        content.body = L("Сповіщення працюють. Так виглядатиме нагадування 👋")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
        let request = UNNotificationRequest(identifier: "test-\(UUID().uuidString)", content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

/// Показує сповіщення навіть тоді, коли Relivo відкритий.
final class ForegroundNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
