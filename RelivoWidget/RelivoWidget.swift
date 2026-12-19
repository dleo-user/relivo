import WidgetKit
import SwiftUI

@main
struct RelivoWidgetBundle: WidgetBundle {
    var body: some Widget {
        RelivoWidget()
    }
}

struct RelivoEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct RelivoProvider: TimelineProvider {
    func placeholder(in context: Context) -> RelivoEntry {
        RelivoEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (RelivoEntry) -> Void) {
        let snapshot = SharedStore.read()
        completion(RelivoEntry(date: .now, snapshot: context.isPreview && (snapshot?.hasContacts != true) ? .preview : (snapshot ?? .empty)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RelivoEntry>) -> Void) {
        let snapshot = SharedStore.read() ?? .empty
        let calendar = Calendar.current
        let now = Date.now
        // Записи на сьогодні й наступні дні: «через 2 дні» має ставати «завтра» опівночі.
        var entries = [RelivoEntry(date: now, snapshot: snapshot)]
        for day in 1...3 {
            if let midnight = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)) {
                entries.append(RelivoEntry(date: midnight, snapshot: snapshot))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct RelivoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RelivoWidget", provider: RelivoProvider()) { entry in
            RelivoWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Relivo"))
        .description(Text("Кому давно не писали і найближчі важливі дати."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Views

enum WidgetPalette {
    static let blue = Color(red: 0x00 / 255, green: 0x8E / 255, blue: 0xFE / 255)
    static let royal = Color(red: 0x09 / 255, green: 0x52 / 255, blue: 0xFC / 255)
    static let indigo = Color(red: 0x4C / 255, green: 0x1B / 255, blue: 0xF0 / 255)
    static let violet = Color(red: 0x8A / 255, green: 0x10 / 255, blue: 0xFD / 255)

    static var gradient: LinearGradient {
        LinearGradient(colors: [blue, royal, indigo, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Ті самі пари, що й в аватарках застосунку.
    static let avatarPairs: [(Color, Color)] = [
        (blue, indigo),
        (indigo, violet),
        (Color(red: 1.0, green: 0.45, blue: 0.55), Color(red: 0.95, green: 0.25, blue: 0.6)),
        (Color(red: 1.0, green: 0.62, blue: 0.2), Color(red: 1.0, green: 0.38, blue: 0.3)),
        (Color(red: 0.2, green: 0.78, blue: 0.55), Color(red: 0.0, green: 0.6, blue: 0.7)),
        (Color(red: 0.35, green: 0.7, blue: 1.0), blue),
    ]
}

enum WidgetText {
    static func days(from now: Date, to date: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// «сьогодні», «завтра», «через 3 дні», «3 дні тому».
    static func relative(_ days: Int) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .named
        return formatter.localizedString(from: DateComponents(day: days))
    }

    static func status(for person: WidgetSnapshot.Person, now: Date) -> String {
        let days = days(from: now, to: person.dueDate)
        if days < 0 { return String(localized: "прострочено") + " · " + relative(days) }
        return relative(days)
    }

    static func dayMonth(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide))
    }
}

struct RelivoWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RelivoEntry

    private var snapshot: WidgetSnapshot { entry.snapshot }
    private var people: [WidgetSnapshot.Person] {
        let today = Calendar.current.startOfDay(for: entry.date)
        let week = Calendar.current.date(byAdding: .day, value: 7, to: today) ?? today
        return snapshot.people.filter { $0.dueDate <= week }
    }
    private var events: [WidgetSnapshot.Event] {
        let today = Calendar.current.startOfDay(for: entry.date)
        return snapshot.events.filter { $0.date >= today || WidgetText.days(from: entry.date, to: $0.date) >= -30 }
    }
    private var dueNow: Int {
        people.filter { WidgetText.days(from: entry.date, to: $0.dueDate) <= 0 }.count
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                inline
            case .accessoryRectangular:
                rectangular
            case .systemSmall:
                small
            case .systemLarge:
                large
            default:
                medium
            }
        }
        .containerBackground(for: .widget) {
            if family == .accessoryInline || family == .accessoryRectangular {
                Color.clear
            } else {
                ZStack {
                    Color(.systemBackground)
                    WidgetPalette.gradient.opacity(0.12)
                }
            }
        }
    }

    // MARK: Lock Screen

    private var inline: some View {
        Group {
            if let first = people.first {
                Label("\(first.name), \(WidgetText.status(for: first, now: entry.date))", systemImage: "person.2.fill")
            } else if let event = events.first {
                Label("\(event.title), \(WidgetText.relative(WidgetText.days(from: entry.date, to: event.date)))", systemImage: event.symbol)
            } else {
                Label("Усі на зв'язку", systemImage: "checkmark.seal.fill")
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Relivo", systemImage: "person.2.fill")
                .font(.caption.weight(.bold))
                .widgetAccentable()
            if people.isEmpty {
                Text("Усі на зв'язку").font(.caption)
            } else {
                ForEach(people.prefix(2)) { person in
                    Text("\(person.name) · \(WidgetText.status(for: person, now: entry.date))")
                        .font(.caption)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Home Screen

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "person.2.wave.2.fill")
                .foregroundStyle(WidgetPalette.gradient)
            Text("Кому написати")
                .font(.subheadline.weight(.bold))
            Spacer(minLength: 0)
            if dueNow > 0 {
                Text("\(dueNow)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(.red, in: Capsule())
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if !snapshot.hasContacts {
                emptyHint
            } else if people.isEmpty {
                caughtUp
            } else {
                ForEach(people.prefix(3)) { person in
                    PersonRow(person: person, now: entry.date, compact: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                header
                if !snapshot.hasContacts {
                    emptyHint
                } else if people.isEmpty {
                    caughtUp
                } else {
                    ForEach(people.prefix(3)) { person in
                        PersonRow(person: person, now: entry.date, compact: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if snapshot.hasContacts {
                VStack(alignment: .leading, spacing: 8) {
                    eventsHeader
                    if events.isEmpty {
                        Text("Найближчим часом подій немає")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(events.prefix(3)) { event in
                            EventRow(event: event, now: entry.date, compact: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if !snapshot.hasContacts {
                emptyHint
            } else {
                if people.isEmpty {
                    caughtUp
                } else {
                    ForEach(people.prefix(4)) { person in
                        PersonRow(person: person, now: entry.date, compact: false)
                    }
                }
                Divider().padding(.vertical, 2)
                eventsHeader
                if events.isEmpty {
                    Text("Найближчим часом подій немає")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(events.prefix(4)) { event in
                        EventRow(event: event, now: entry.date, compact: false)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var eventsHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "gift.fill").foregroundStyle(.pink)
            Text("Важливі дати").font(.subheadline.weight(.bold))
        }
    }

    private var caughtUp: some View {
        Label("Усі на зв'язку", systemImage: "checkmark.seal.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.green)
    }

    private var emptyHint: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Відкрийте Relivo і додайте друзів")
                .font(.caption)
                .foregroundStyle(.secondary)
            // Технічна підказка, чому віджет не бачить даних (код Keychain).
            Text(verbatim: "kc \(SharedStore.lastReadStatus.map(String.init) ?? "-") · \(SharedStore.defaultKeychainGroup)")
                .font(.system(size: 8).monospaced())
                .foregroundStyle(.tertiary)
                .lineLimit(2)
        }
    }
}

private struct PersonRow: View {
    let person: WidgetSnapshot.Person
    let now: Date
    let compact: Bool

    var body: some View {
        let days = WidgetText.days(from: now, to: person.dueDate)
        let pair = WidgetPalette.avatarPairs[person.colorIndex % WidgetPalette.avatarPairs.count]
        HStack(spacing: 8) {
            ZStack {
                LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(person.initials)
                    .font(.system(size: compact ? 10 : 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: compact ? 24 : 32, height: compact ? 24 : 32)
            .clipShape(Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text(person.name)
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(WidgetText.status(for: person, now: now))
                    .font(.caption2)
                    .foregroundStyle(days < 0 ? .red : (days == 0 ? .orange : .secondary))
                    .lineLimit(1)
            }
        }
    }
}

private struct EventRow: View {
    let event: WidgetSnapshot.Event
    let now: Date
    let compact: Bool

    var body: some View {
        let days = WidgetText.days(from: now, to: event.date)
        HStack(spacing: 8) {
            Image(systemName: event.symbol)
                .font(compact ? .caption : .subheadline)
                .foregroundStyle(.pink)
                .frame(width: compact ? 24 : 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(compact ? event.person : "\(event.title) · \(event.person)")
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(days <= 0 ? String(localized: "сьогодні") : "\(WidgetText.relative(days)), \(WidgetText.dayMonth(event.date))")
                    .font(.caption2)
                    .foregroundStyle(days <= 0 ? .pink : .secondary)
                    .lineLimit(1)
            }
        }
    }
}

extension WidgetSnapshot {
    /// Приклад для галереї віджетів.
    static var preview: WidgetSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }
        func person(_ name: String, due: Int, color: Int) -> Person {
            Person(id: UUID(), name: name, initials: String(name.prefix(1)), dueDate: day(due), colorIndex: color)
        }
        return WidgetSnapshot(
            generatedAt: .now,
            people: [
                person(String(localized: "Андрій"), due: -2, color: 0),
                person(String(localized: "Оля"), due: 0, color: 2),
                person(String(localized: "Марко"), due: 3, color: 4),
            ],
            events: [
                Event(id: UUID(), title: String(localized: "День народження"), person: String(localized: "Оля"), date: day(5), symbol: "birthday.cake.fill"),
                Event(id: UUID(), title: String(localized: "Річниця"), person: String(localized: "Андрій"), date: day(12), symbol: "heart.fill"),
            ],
            hasContacts: true
        )
    }
}
