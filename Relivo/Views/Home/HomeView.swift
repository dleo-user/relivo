import SwiftUI
import SwiftData

/// Контакт із терміном зв'язку.
struct DueItem: Identifiable {
    let contact: Contact
    let daysLeft: Int
    var id: UUID { contact.id }
}

/// Яку групу показують плитки вгорі «Сьогодні».
enum DueFilter: String, Hashable, CaseIterable, Identifiable {
    case overdue, today, upcoming

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overdue: String(localized: "Прострочені")
        case .today: String(localized: "Сьогодні")
        case .upcoming: String(localized: "Найближчі")
        }
    }

    var symbol: String {
        switch self {
        case .overdue: "exclamationmark.circle.fill"
        case .today: "sun.max.fill"
        case .upcoming: "calendar"
        }
    }

    var tint: Color {
        switch self {
        case .overdue: .red
        case .today: .orange
        case .upcoming: Brand.royal
        }
    }

    func contains(_ item: DueItem) -> Bool {
        switch self {
        case .overdue: item.daysLeft < 0
        case .today: item.daysLeft == 0
        case .upcoming: item.daysLeft > 0 && item.daysLeft <= HomeView.upcomingWindow
        }
    }

    /// Усі контакти з терміном зв'язку, найтерміновіші спершу.
    static func dueItems(_ contacts: [Contact], now: Date, calendar: Calendar = .current) -> [DueItem] {
        contacts
            .compactMap { contact -> DueItem? in
                guard let days = contact.daysUntilDue(from: now, calendar: calendar) else { return nil }
                return DueItem(contact: contact, daysLeft: days)
            }
            .sorted {
                if $0.daysLeft != $1.daysLeft { return $0.daysLeft < $1.daysLeft }
                return $0.contact.displayName.localizedStandardCompare($1.contact.displayName) == .orderedAscending
            }
    }
}

struct HomeView: View {
    /// Скільки днів уперед показувати в «Найближчі».
    static let upcomingWindow = 7
    /// Скільки днів уперед показувати важливі дати.
    static let eventsWindow = 30

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Query(filter: #Predicate<Contact> { $0.isFullContact == true }) private var contacts: [Contact]
    @Query private var importantDates: [ImportantDate]

    @State private var now = Date()
    @State private var showAddContact = false
    @State private var importedDraft: ImportedDraft?
    @State private var showSettings = false
    @State private var loggingContact: Contact?
    @State private var hapticTick = 0
    /// Великий заголовок згорнувся: шестерня ховається, щоб не відволікати від дати вгорі.
    @State private var titleCollapsed = false
    @Namespace private var zoom

    var body: some View {
        let items = dueItems
        let overdue = items.filter(DueFilter.overdue.contains)
        let today = items.filter(DueFilter.today.contains)
        let upcoming = items.filter(DueFilter.upcoming.contains)
        let events = eventItems

        NavigationStack {
            List {
                Section {
                    SummaryHeader(overdue: overdue.count, today: today.count, upcoming: upcoming.count)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                }

                if contacts.isEmpty {
                    Section {
                        FirstLaunchView(onAdd: { showAddContact = true })
                            .listRowBackground(Color.clear)
                    }
                } else if overdue.isEmpty && today.isEmpty && upcoming.isEmpty {
                    Section {
                        ContentUnavailableView {
                            Label("Сьогодні нікому не треба писати 🎉", systemImage: "checkmark.seal.fill")
                                .symbolRenderingMode(.multicolor)
                                .symbolEffect(.bounce, options: .nonRepeating, value: items.count)
                        } description: {
                            Text(caughtUpText(next: items.first))
                        }
                        .listRowBackground(Color.clear)
                    }
                }

                dueSection("Прострочені", symbol: "exclamationmark.circle.fill", tint: .red, items: overdue)
                dueSection("Сьогодні", symbol: "sun.max.fill", tint: .orange, items: today)
                dueSection("Найближчі", symbol: "calendar", tint: Brand.royal, items: upcoming)

                if !events.isEmpty {
                    Section {
                        ForEach(events) { event in
                            NavigationLink(value: event.contact) {
                                EventRow(item: event)
                            }
                        }
                    } header: {
                        SectionHeader(title: "Важливі дати", symbol: "gift.fill", tint: .pink, count: events.count)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(BrandBackground())
            .animation(.spring(duration: 0.4), value: items.map(\.id))
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 40
            } action: { _, collapsed in
                withAnimation(.smooth(duration: 0.25)) { titleCollapsed = collapsed }
            }
            .navigationTitle("Сьогодні")
            .navigationSubtitle(now.weekdayDayMonth)
            .toolbar {
                if !titleCollapsed {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Налаштування", systemImage: "gearshape") { showSettings = true }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    AddContactMenu(showNew: $showAddContact, imported: $importedDraft)
                }
            }
            .navigationDestination(for: Contact.self) { contact in
                ContactDetailView(contact: contact)
                    .navigationTransition(.zoom(sourceID: contact.id, in: zoom))
            }
            .navigationDestination(for: DueFilter.self) { filter in
                DueListView(filter: filter)
            }
            .navigationDestination(for: FamilyTreeRoute.self) { route in
                FamilyTreeView(root: route.contact)
            }
            .sheet(isPresented: $showAddContact) {
                ContactEditorView(contact: nil)
            }
            .sheet(item: $importedDraft) { item in
                ContactEditorView(contact: nil, draft: item.draft)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(item: $loggingContact) { contact in
                LogInteractionSheet(contact: contact)
            }
            .sensoryFeedback(.success, trigger: hapticTick)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = Date() }
            }
        }
    }

    // MARK: - Data

    private var dueItems: [DueItem] {
        DueFilter.dueItems(contacts, now: now)
    }

    private var eventItems: [EventItem] {
        UpcomingEvents.items(from: importantDates, now: now, window: Self.eventsWindow)
    }

    /// Підказка, коли всі на зв'язку: хто наступний і коли.
    private func caughtUpText(next: DueItem?) -> String {
        guard let next else { return L("Усі на зв'язку. Можна просто відпочити.") }
        return L("Усі на зв'язку. Наступний контакт: %@, %@.", next.contact.displayName, RelativeDay.phrase(next.daysLeft))
    }

    // MARK: - Sections

    @ViewBuilder
    private func dueSection(_ title: String, symbol: String, tint: Color, items: [DueItem]) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { item in
                    NavigationLink(value: item.contact) {
                        DueRow(item: item)
                    }
                    .matchedTransitionSource(id: item.contact.id, in: zoom)
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            quickLog(item.contact)
                        } label: {
                            Label("Зв'язався", systemImage: "checkmark.circle.fill")
                        }
                        .tint(.green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            snooze(item.contact, days: 1)
                        } label: {
                            Label("Відкласти", systemImage: "clock.arrow.circlepath")
                        }
                        .tint(.orange)
                        if PhoneLinks.call(item.contact.phone) != nil {
                            Button {
                                CallTracker.shared.call(item.contact, openURL: openURL)
                            } label: {
                                Label("Подзвонити", systemImage: "phone.fill")
                            }
                            .tint(.blue)
                        }
                    }
                    .contextMenu {
                        ContactQuickMenu(
                            contact: item.contact,
                            onLog: { kind in quickLog(item.contact, kind: kind) },
                            onLogDetailed: { loggingContact = item.contact },
                            onSnooze: { days in snooze(item.contact, days: days) }
                        )
                    }
                }
            } header: {
                SectionHeader(title: title, symbol: symbol, tint: tint, count: items.count)
            }
        }
    }

    // MARK: - Actions

    private func quickLog(_ contact: Contact, kind: InteractionKind? = nil) {
        withAnimation(.spring(duration: 0.4)) {
            contact.logInteraction(kind ?? contact.defaultInteractionKind, in: context)
        }
        try? context.save()
        hapticTick += 1
    }

    private func snooze(_ contact: Contact, days: Int) {
        withAnimation(.spring(duration: 0.4)) {
            contact.snooze(days: days, from: now)
        }
        try? context.save()
        hapticTick += 1
    }
}

// MARK: - Pieces

struct SectionHeader: View {
    let title: String
    let symbol: String
    let tint: Color
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(L(title))
            Spacer()
            Text("\(count)")
                .contentTransition(.numericText(value: Double(count)))
                .foregroundStyle(.secondary)
        }
        .font(.subheadline.weight(.semibold))
        .textCase(nil)
        .foregroundStyle(.primary)
    }
}

struct SummaryHeader: View {
    let overdue: Int
    let today: Int
    let upcoming: Int

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // На найбільших розмірах шрифту плитки стають одна під одною.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        GlassEffectContainer(spacing: 10) {
            layout {
                StatTile(value: overdue, filter: .overdue)
                StatTile(value: today, filter: .today)
                StatTile(value: upcoming, filter: .upcoming)
            }
        }
    }
}

/// Плитка з кількістю; натискання відкриває список цих людей.
struct StatTile: View {
    let value: Int
    let filter: DueFilter

    private var title: String { filter.title }
    private var symbol: String { filter.symbol }
    private var tint: Color { filter.tint }

    var body: some View {
        NavigationLink(value: filter) {
            content
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(tint.opacity(0.10)).interactive(), in: .rect(cornerRadius: 22))
        .accessibilityHint(Text("Показати список"))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: value)
            Text("\(value)")
                .font(.system(.title, design: .rounded, weight: .bold))
                .contentTransition(.numericText(value: Double(value)))
                .animation(.snappy, value: value)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .contentShape(.rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

/// Список людей з однієї плитки: прострочені, сьогодні або найближчі.
struct DueListView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Contact> { $0.isFullContact == true }) private var contacts: [Contact]
    let filter: DueFilter
    @State private var hapticTick = 0

    var body: some View {
        let items = DueFilter.dueItems(contacts, now: .now).filter(filter.contains)
        List {
            if items.isEmpty {
                ContentUnavailableView {
                    Label(emptyTitle, systemImage: "checkmark.seal.fill")
                        .symbolRenderingMode(.multicolor)
                } description: {
                    Text(emptyText)
                }
                .listRowBackground(Color.clear)
            }
            ForEach(items) { item in
                NavigationLink(value: item.contact) {
                    DueRow(item: item)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button {
                        withAnimation(.spring(duration: 0.4)) {
                            item.contact.logInteraction(item.contact.defaultInteractionKind, in: context)
                        }
                        try? context.save()
                        hapticTick += 1
                    } label: {
                        Label("Зв'язався", systemImage: "checkmark.circle.fill")
                    }
                    .tint(.green)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(BrandBackground())
        .animation(.spring(duration: 0.4), value: items.map(\.id))
        .navigationTitle(filter.title)
        .sensoryFeedback(.success, trigger: hapticTick)
    }

    private var emptyTitle: String {
        switch filter {
        case .overdue: String(localized: "Немає прострочених")
        case .today: String(localized: "На сьогодні нікого")
        case .upcoming: String(localized: "Найближчий тиждень вільний")
        }
    }

    private var emptyText: String {
        switch filter {
        case .overdue: String(localized: "Ви з усіма на зв'язку вчасно.")
        case .today: String(localized: "Сьогодні нікому не треба писати.")
        case .upcoming: String(localized: "У найближчі 7 днів нікому не треба писати.")
        }
    }
}

struct DueRow: View {
    let item: DueItem

    private var statusText: String {
        switch item.daysLeft {
        case ..<0: L("Прострочено на %@", RelativeDay.span(-item.daysLeft))
        case 0: L("Варто зв'язатися сьогодні")
        default: L("Зв'язатися %@", RelativeDay.phrase(item.daysLeft))
        }
    }

    private var statusColor: Color {
        switch item.daysLeft {
        case ..<0: .red
        case 0: .orange
        default: .secondary
        }
    }

    private var lastText: String {
        guard let last = item.contact.lastInteraction else { return L("Ще не записано жодної розмови") }
        let days = RelativeDay.daysBetween(last.date, .now)
        return "\(last.kind.title) · \(RelativeDay.phrase(-days))"
    }

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(contact: item.contact, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                DemoName(contact: item.contact)
                    .font(.headline)
                    .lineLimit(1)
                Text(statusText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(statusColor)
                Text(lastText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                TagStrip(tags: item.contact.sortedTags)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
    }
}

struct EventRow: View {
    let item: EventItem

    private var subtitle: String {
        var parts = [item.ownerTitle, item.whenText]
        if item.relationLabel != nil { parts.insert(item.contact.displayName, at: 1) }
        if item.date.kind == .birthday, let age = item.date.turningAge(on: item.on) {
            parts.append(L("виповнюється %@", Plural.years(age)))
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            SymbolBadge(symbol: item.date.kind.symbol, tint: item.date.kind.tint, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.date.displayTitle)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(item.daysLeft == 0 ? AnyShapeStyle(.pink) : AnyShapeStyle(.secondary))
            }
        }
        .padding(.vertical, 2)
    }
}

/// Меню довгого натискання для контакту.
struct ContactQuickMenu: View {
    @Environment(\.openURL) private var openURL
    let contact: Contact
    let onLog: (InteractionKind) -> Void
    let onLogDetailed: () -> Void
    let onSnooze: (Int) -> Void

    var body: some View {
        Section("Записати розмову") {
            ForEach(InteractionKind.allCases) { kind in
                Button(kind.title, systemImage: kind.symbol) { onLog(kind) }
            }
            Button("Детальніше…", systemImage: "square.and.pencil") { onLogDetailed() }
        }
        Menu("Відкласти", systemImage: "clock.arrow.circlepath") {
            Button("На 1 день") { onSnooze(1) }
            Button("На 3 дні") { onSnooze(3) }
            Button("На тиждень") { onSnooze(7) }
        }
        if PhoneLinks.call(contact.phone) != nil {
            Button("Подзвонити", systemImage: "phone.fill") { CallTracker.shared.call(contact, openURL: openURL) }
        }
    }
}

struct FirstLaunchView: View {
    @Environment(\.modelContext) private var context
    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 52
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.2.wave.2.fill")
                .font(.system(size: iconSize))
                .foregroundStyle(Brand.gradient)
            Text("Почнімо з ваших людей")
                .font(.title2.bold())
            Text("Додайте друга, задайте, як часто хочете спілкуватися, і Relivo підкаже, кому час написати.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                onAdd()
            } label: {
                // Невидима копія іконки праворуч врівноважує ту, що ліворуч,
                // тож текст стоїть точно по центру кнопки.
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                    Text("Додати контакт")
                    Image(systemName: "plus").hidden()
                }
                .font(.headline)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            VStack(spacing: 4) {
                Button("Показати демо-контакти") {
                    withAnimation(.spring) { SampleData.populate(in: context) }
                    Haptics.success()
                }
                .font(.subheadline)
                .buttonStyle(.glass)
                Text("Прибрати їх можна в Налаштуваннях → «Демо-дані».")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

/// Кнопка «+»: новий контакт або з адресної книги iPhone.
struct AddContactMenu: View {
    @Binding var showNew: Bool
    @Binding var imported: ImportedDraft?

    var body: some View {
        Menu {
            Button("Новий контакт", systemImage: "person.badge.plus") { showNew = true }
            Button("З адресної книги", systemImage: "book.closed") {
                AddressBookPicker.shared.present { draft in
                    imported = ImportedDraft(draft: draft)
                }
            }
        } label: {
            Label("Додати контакт", systemImage: "plus")
        }
    }
}

enum PhoneLinks {
    static func digits(_ phone: String) -> String {
        phone.filter { $0.isNumber || $0 == "+" }
    }

    static func call(_ phone: String) -> URL? {
        let d = digits(phone)
        return d.isEmpty ? nil : URL(string: "tel:\(d)")
    }

    static func sms(_ phone: String) -> URL? {
        let d = digits(phone)
        return d.isEmpty ? nil : URL(string: "sms:\(d)")
    }

    static func telegram(_ username: String) -> URL? {
        let name = username.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard !name.isEmpty, let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        return URL(string: "https://t.me/\(encoded)")
    }

    static func email(_ address: String) -> URL? {
        let a = address.trimmingCharacters(in: .whitespaces)
        return a.isEmpty ? nil : URL(string: "mailto:\(a)")
    }
}
