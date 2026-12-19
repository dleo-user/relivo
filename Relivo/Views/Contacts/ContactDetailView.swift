import SwiftUI
import SwiftData
import UIKit

struct ContactDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let contact: Contact

    @State private var showEditor = false
    @State private var showLog = false
    @State private var showCheckIn = false
    @State private var showBirthday = false
    @State private var dateRoute: DateRoute?
    @State private var showCustomFrequency = false
    @State private var confirmDelete = false
    @State private var isDeleting = false
    @State private var hapticTick = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            if isDeleting {
                Color.clear
            } else {
                VStack(spacing: 16) {
                    header
                    quickActions
                    rhythmCard
                    if !contact.tags.isEmpty { tagsCard }
                    if hasContactInfo { contactInfoCard }
                    datesCard
                    familyCard
                    historyCard
                    if !contact.notes.isEmpty { notesCard }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
                .animation(.spring(duration: 0.4), value: contact.interactions.count)
            }
        }
        .background(BrandBackground())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Змінити") { showEditor = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Ще", systemImage: "ellipsis") {
                    Button("Відкласти на 1 день", systemImage: "clock.arrow.circlepath") { snooze(1) }
                    Button("Відкласти на тиждень", systemImage: "calendar.badge.clock") { snooze(7) }
                    Divider()
                    Button("Видалити контакт", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            ContactEditorView(contact: contact)
        }
        .sheet(isPresented: $showLog) {
            LogInteractionSheet(contact: contact)
        }
        .sheet(isPresented: $showCheckIn) {
            LogInteractionSheet(contact: contact, quickCheckIn: true)
        }
        .sheet(isPresented: $showBirthday) {
            BirthdaySheet(contact: contact)
        }
        .sheet(item: $dateRoute) { route in
            ImportantDateSheet(contact: contact, existing: route.date)
        }
        .sheet(isPresented: $showCustomFrequency) {
            CustomFrequencySheet(contact: contact)
        }
        .confirmationDialog("Видалити \(contact.displayName)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Видалити", role: .destructive) { deleteContact() }
        } message: {
            Text("Історію спілкування і важливі дати також буде видалено.")
        }
        .sensoryFeedback(.success, trigger: hapticTick)
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 10) {
            AvatarView(contact: contact, size: 104)
                .shadow(color: Brand.indigo.opacity(0.25), radius: 16, y: 8)
            DemoName(contact: contact)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            if !contact.nickname.isEmpty && contact.nickname != contact.plainName {
                Text("«\(contact.nickname)»")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            statusCapsule
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var statusCapsule: some View {
        if let days = contact.daysUntilDue() {
            let tint = Self.statusTint(days)
            Text(Self.statusText(days))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .glassEffect(.regular.tint(tint.opacity(0.12)), in: .capsule)
                .contentTransition(.opacity)
        }
    }

    private static func statusText(_ days: Int) -> String {
        switch days {
        case ..<0: L("Прострочено на %@", RelativeDay.span(-days))
        case 0: L("Варто зв'язатися сьогодні")
        default: L("Наступний зв'язок %@", RelativeDay.phrase(days))
        }
    }

    private static func statusTint(_ days: Int) -> Color {
        switch days {
        case ..<0: .red
        case 0: .orange
        default: Brand.royal
        }
    }

    // MARK: - Quick actions

    private var quickActions: some View {
        // На найбільших розмірах шрифту кнопки стають одна під одною.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return GlassEffectContainer(spacing: 10) {
            layout {
                QuickActionButton(title: "Зв'язався", symbol: "checkmark.circle.fill", tint: .green) {
                    showCheckIn = true
                }
                QuickActionButton(title: "Записати", symbol: "square.and.pencil", tint: Brand.indigo) {
                    showLog = true
                }
                if PhoneLinks.call(contact.phone) != nil {
                    QuickActionButton(title: "Дзвінок", symbol: "phone.fill", tint: .blue) {
                        CallTracker.shared.call(contact, openURL: openURL)
                    }
                }
                if let url = writeURL {
                    // Натискання відкриває головний месенджер, утримання — список усіх.
                    QuickActionMenuButton(title: "Написати", symbol: "paperplane.fill", tint: Brand.blue) {
                        makeWriteMenu()
                    } primaryAction: {
                        openURL(url)
                    }
                }
            }
        }
    }

    /// «Написати» відкриває головний месенджер, а без месенджерів — SMS.
    private var writeURL: URL? {
        if let primary = contact.primaryMessenger, let url = primary.url(for: contact.handle(for: primary)) { return url }
        return PhoneLinks.sms(contact.phone)
    }

    /// Утримання «Написати»: усі месенджери з логотипами (нативне меню iOS).
    private func makeWriteMenu() -> UIMenu {
        let messengers = contact.messengers
        let open = openURL
        var items: [UIMenuElement] = []
        for messenger in messengers {
            guard let url = messenger.url(for: contact.handle(for: messenger)) else { continue }
            let action = MenuAction.make(title: messenger.title, image: MessengerLogo.menuUIImage(messenger)) { open(url) }
            if messenger == contact.primaryMessenger && messengers.count > 1 {
                action.subtitle = L("Головний")
            }
            items.append(action)
        }
        if let sms = PhoneLinks.sms(contact.phone) {
            items.append(MenuAction.make(title: "SMS", image: UIImage(systemName: "message.fill")) { open(sms) })
        }
        var sections: [UIMenuElement] = [UIMenu(options: .displayInline, children: items)]
        if messengers.count > 1 {
            let current = contact.primaryMessenger ?? messengers[0]
            let choices = messengers.map { messenger in
                MenuAction.make(title: messenger.title, state: messenger == current ? .on : .off) {
                    contact.setPrimaryMessenger(messenger)
                    try? context.save()
                    hapticTick += 1
                }
            }
            sections.append(UIMenu(title: L("Головний месенджер"), image: UIImage(systemName: "star"), children: choices))
        }
        return UIMenu(children: sections)
    }

    // MARK: - Cards

    private var rhythmCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Ритм спілкування", symbol: "metronome.fill")
            LabelValueLayout(label: "Частота") {
                frequencyMenu
            }
            InfoRow(label: "Останній зв'язок", value: lastContactText)
            if let due = contact.dueDate() {
                InfoRow(label: "Наступний", value: due.dayMonth)
            }
        }
        .card()
    }

    private var frequencyText: String {
        let text = FrequencyPreset.describe(days: contact.effectiveFrequencyDays)
        if let tag = contact.frequencySourceTag { return L("%@ (мітка «%@»)", text, tag.displayName) }
        return text
    }

    /// Найчастіша частота з міток контакту, якщо є.
    private var tagFrequency: (days: Int, tag: ContactTag)? {
        var best: (days: Int, tag: ContactTag)?
        for tag in contact.sortedTags {
            guard let days = tag.defaultFrequencyDays, days > 0 else { continue }
            if best == nil || days < best!.days { best = (days, tag) }
        }
        return best
    }

    /// Частоту для цієї людини можна змінити просто на картці, без редактора.
    private var frequencyMenu: some View {
        Menu {
            Picker("Частота", selection: Binding<Int?> {
                contact.frequencyDays
            } set: { days in
                setFrequency(days)
            }) {
                if let inherited = tagFrequency {
                    Label("Як у мітці «\(inherited.tag.displayName)»", systemImage: "tag").tag(Int?.none)
                } else {
                    Text("Без нагадувань").tag(Int?.none)
                }
                ForEach(FrequencyPreset.allCases) { preset in
                    Text(preset.title).tag(Int?.some(preset.rawValue))
                }
                if let days = contact.frequencyDays, days > 0, FrequencyPreset(rawValue: days) == nil {
                    Text(FrequencyPreset.describe(days: days)).tag(Int?.some(days))
                }
                if tagFrequency != nil {
                    Text("Не нагадувати").tag(Int?.some(0))
                }
            }
            Divider()
            Button("Своя кількість днів…", systemImage: "slider.horizontal.3") { showCustomFrequency = true }
        } label: {
            HStack(spacing: 4) {
                Text(frequencyText)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(Brand.royal)
        }
        .menuOrder(.fixed)
    }

    private func setFrequency(_ days: Int?) {
        withAnimation(.spring) { contact.frequencyDays = days }
        try? context.save()
        hapticTick += 1
    }

    private var lastContactText: String {
        guard let last = contact.lastInteraction else { return L("ще не записано") }
        let days = RelativeDay.daysBetween(last.date, .now)
        // Назва месенджера лишається з великої літери: «повідомлення · Telegram».
        let channel = last.channel.map { " · \($0.title)" } ?? ""
        return "\(RelativeDay.phrase(-days).capitalizedFirst), \(last.kind.title.lowercased())\(channel)"
    }

    private var tagsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Мітки", symbol: "tag.fill")
            FlowLayout(spacing: 6) {
                ForEach(contact.sortedTags) { tag in
                    TagChip(tag: tag)
                }
            }
        }
        .card()
    }

    private var hasContactInfo: Bool {
        !contact.phone.isEmpty || !contact.email.isEmpty || !contact.messengers.isEmpty || !contact.customFields.isEmpty
    }

    private var contactInfoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Контакти", symbol: "person.text.rectangle.fill")
            if !contact.phone.isEmpty {
                LabelValueLayout(label: "Телефон") {
                    Button(contact.phone) { CallTracker.shared.call(contact, openURL: openURL) }
                        .foregroundStyle(Brand.royal)
                }
            }
            if !contact.email.isEmpty {
                LinkRow(label: "Email", value: contact.email, url: PhoneLinks.email(contact.email))
            }
            let messengers = contact.messengers
            ForEach(messengers) { messenger in
                MessengerRow(
                    messenger: messenger,
                    handle: contact.handle(for: messenger),
                    isPrimary: messengers.count > 1 && messenger == messengers.first
                )
            }
            ForEach(contact.sortedCustomFields) { field in
                InfoRow(label: field.label, value: field.value)
            }
        }
        .card()
    }

    private var datesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Важливі дати", symbol: "gift.fill")
            if contact.birthday == nil {
                // День народження — найчастіша дата, тож додаємо її одним дотиком.
                Button { showBirthday = true } label: {
                    HStack(spacing: 12) {
                        SymbolBadge(symbol: "birthday.cake", tint: .pink)
                        Text("Додати день народження")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.pink)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            ForEach(contact.importantDates.sorted { ($0.month, $0.day) < ($1.month, $1.day) }) { date in
                let row = HStack(spacing: 12) {
                    SymbolBadge(symbol: date.kind.symbol, tint: date.kind.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(date.displayTitle).font(.subheadline.weight(.semibold))
                        Text(dateSubtitle(date)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Button {
                    if date.kind == .birthday { showBirthday = true } else { dateRoute = DateRoute(date: date) }
                } label: {
                    HStack {
                        row
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            ForEach(sortedRelativeBirthdays) { entry in
                HStack(spacing: 12) {
                    SymbolBadge(symbol: "birthday.cake", tint: .pink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(entry.relation.label): \(entry.relation.other.displayName)")
                            .font(.subheadline.weight(.semibold))
                        Text(dateSubtitle(entry.date)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Button { dateRoute = DateRoute(date: nil) } label: {
                Label("Додати важливу дату", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(Brand.royal)
                    .contentShape(.rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(Brand.royal.opacity(0.12)).interactive(), in: .rect(cornerRadius: 16))
        }
        .card()
    }

    /// Дні народження родичів, найближчі спершу.
    private var sortedRelativeBirthdays: [RelativeBirthday] {
        contact.relativeBirthdays.sorted { lhs, rhs in
            let l = lhs.date.nextOccurrence() ?? .distantFuture
            let r = rhs.date.nextOccurrence() ?? .distantFuture
            return l < r
        }
    }

    private func dateSubtitle(_ date: ImportantDate) -> String {
        var parts: [String] = []
        if let next = date.nextOccurrence() {
            if date.isOngoing(start: next) {
                parts.append(L("%@, триває зараз", date.dateText(from: next)))
            } else {
                parts.append("\(date.dateText(from: next)), \(RelativeDay.phrase(RelativeDay.daysBetween(.now, next)))")
            }
            if date.kind == .birthday, let age = date.turningAge(on: next) {
                parts.append(L("виповнюється %@", Plural.years(age)))
            }
        } else if let year = date.year,
                  let past = ImportantDate.makeDate(year: year, month: date.month, day: date.day, calendar: .current) {
            parts.append(date.isRange ? "\(date.dateText(from: past)) \(year)" : past.dayMonthYear)
        }
        return parts.joined(separator: " · ")
    }

    private var familyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Родина", symbol: "figure.2.and.child.holdinghands")
            if contact.familyRelations.isEmpty {
                Text("Додайте партнера, батьків, братів і сестер, дітей. Їхні дні народження з'являться у важливих датах.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(contact.familyRelations) { relation in
                if relation.other.isFullContact {
                    NavigationLink(value: relation.other) {
                        FamilyRow(relation: relation)
                    }
                    .buttonStyle(.plain)
                } else {
                    FamilyRow(relation: relation)
                }
            }
            NavigationLink(value: FamilyTreeRoute(contact: contact)) {
                Label("Родинне дерево", systemImage: "point.3.filled.connected.trianglepath.dotted")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(Brand.indigo)
                    .contentShape(.rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(Brand.indigo.opacity(0.12)).interactive(), in: .rect(cornerRadius: 16))
        }
        .card()
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardTitle("Історія", symbol: "clock.fill")
                Spacer()
                Button("Додати", systemImage: "plus") { showLog = true }
                    .font(.subheadline.weight(.semibold))
                    .labelStyle(.iconOnly)
            }
            let items = contact.sortedInteractions
            if items.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    SymbolBadge(symbol: "bubble.left.and.bubble.right.fill", tint: .secondary)
                    Text("Тут з'являться ваші розмови. Проведіть по контакту вправо на головному екрані або натисніть «Зв'язався».")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(items) { interaction in
                    InteractionRow(interaction: interaction)
                        .contextMenu {
                            Button("Видалити запис", systemImage: "trash", role: .destructive) {
                                withAnimation(.spring) { context.delete(interaction) }
                                try? context.save()
                                Haptics.tap()
                            }
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .card()
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("Нотатки", symbol: "note.text")
            Text(contact.notes)
                .font(.body)
                .textSelection(.enabled)
        }
        .card()
    }

    // MARK: - Actions

    private func snooze(_ days: Int) {
        withAnimation(.spring) { contact.snooze(days: days) }
        try? context.save()
        hapticTick += 1
    }

    private func deleteContact() {
        Haptics.warning()
        isDeleting = true
        dismiss()
        let target = contact
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            context.delete(target)
            try? context.save()
        }
    }
}

// MARK: - Pieces

/// Яку дату відкрити в аркуші: нову (`date == nil`) чи наявну.
struct DateRoute: Identifiable {
    let id = UUID()
    let date: ImportantDate?
}

/// Своя частота спілкування для однієї людини.
struct CustomFrequencySheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let contact: Contact
    @State private var days: Int

    init(contact: Contact) {
        self.contact = contact
        _days = State(initialValue: max(contact.effectiveFrequencyDays ?? 21, 1))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Кожні \(Plural.days(days))", value: $days, in: 1...365)
                        .sensoryFeedback(.selection, trigger: days)
                } footer: {
                    Text("Ця частота діє лише для \(contact.plainName) і важливіша за частоту з міток.")
                }
            }
            .navigationTitle("Як часто спілкуватися")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти", systemImage: "checkmark") {
                        contact.frequencyDays = days
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.height(260)])
    }
}

struct CardTitle: View {
    let title: String
    let symbol: String

    init(_ title: String, symbol: String) {
        self.title = title
        self.symbol = symbol
    }

    var body: some View {
        Label(L(title), systemImage: symbol)
            .font(.headline)
            .foregroundStyle(.primary)
    }
}

/// Підпис і значення в один рядок; на найбільших шрифтах значення переходить під підпис.
struct LabelValueLayout<Value: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let label: String
    @ViewBuilder let value: Value

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(L(label)).foregroundStyle(.secondary)
            if !stacked { Spacer(minLength: 12) }
            value.multilineTextAlignment(stacked ? .leading : .trailing)
        }
        .font(.subheadline)
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        LabelValueLayout(label: label) {
            Text(value)
        }
    }
}

struct LinkRow: View {
    @Environment(\.openURL) private var openURL
    let label: String
    let value: String
    let url: URL?

    var body: some View {
        LabelValueLayout(label: label) {
            if let url {
                Button(value) { openURL(url) }
                    .foregroundStyle(Brand.royal)
            } else {
                Text(value)
            }
        }
    }
}

struct MessengerRow: View {
    @Environment(\.openURL) private var openURL
    let messenger: Messenger
    let handle: String
    let isPrimary: Bool

    var body: some View {
        HStack(spacing: 10) {
            MessengerLogo(messenger: messenger, size: 24)
            Text(messenger.title).foregroundStyle(.secondary)
            if isPrimary {
                Image(systemName: "star.fill")
                    .font(.caption2)
                    .foregroundStyle(.yellow)
                    .accessibilityLabel("Головний")
            }
            Spacer(minLength: 12)
            if let url = messenger.url(for: handle) {
                Button(handle) { openURL(url) }
                    .foregroundStyle(Brand.royal)
            } else {
                Text(handle)
            }
        }
        .font(.subheadline)
        .lineLimit(1)
    }
}

struct QuickActionButton: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void
    @State private var tapCount = 0

    var body: some View {
        Button {
            tapCount += 1
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.title3)
                    .symbolEffect(.bounce, value: tapCount)
                Text(L(title))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(tint.opacity(0.12)).interactive(), in: .rect(cornerRadius: 20))
    }
}

/// Та сама кнопка, але з меню: натискання робить головну дію, утримання показує меню.
/// Під капотом звичайна UIButton з `menu`, як у системних застосунках:
/// утримання дає стандартну вібрацію й анімацію появи меню, а кнопка плавно «притискається».
struct QuickActionMenuButton: View {
    let title: String
    let symbol: String
    let tint: Color
    let menu: () -> UIMenu
    let primaryAction: () -> Void
    @State private var tapCount = 0
    @State private var isPressed = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title3)
                .symbolEffect(.bounce, value: tapCount)
            Text(L(title))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .allowsHitTesting(false)
        .overlay {
            MenuButtonBridge(menu: menu, primaryAction: {
                tapCount += 1
                primaryAction()
            }, isPressed: $isPressed)
            .accessibilityLabel(Text(L(title)))
        }
        .glassEffect(.regular.tint(tint.opacity(isPressed ? 0.22 : 0.12)), in: .rect(cornerRadius: 20))
        .scaleEffect(isPressed ? 0.95 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
    }
}

/// Дія для меню UIKit, що виконується на головному потоці.
@MainActor
private final class MenuAction {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }

    static func make(title: String, image: UIImage? = nil, state: UIMenuElement.State = .off, _ run: @escaping () -> Void) -> UIAction {
        let box = MenuAction(run)
        return UIAction(title: title, image: image, state: state) { _ in
            MainActor.assumeIsolated { box.run() }
        }
    }
}

/// Прозора UIButton поверх кнопки: головна дія за натисканням і нативне меню за утриманням.
private struct MenuButtonBridge: UIViewRepresentable {
    let menu: () -> UIMenu
    let primaryAction: () -> Void
    @Binding var isPressed: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MenuButton {
        let button = MenuButton(type: .custom)
        button.backgroundColor = .clear
        button.showsMenuAsPrimaryAction = false
        let coordinator = context.coordinator
        button.addAction(MenuAction.make(title: "") { coordinator.primaryAction?() }, for: .primaryActionTriggered)
        button.onHighlight = { highlighted in coordinator.onPressed?(highlighted) }
        return button
    }

    func updateUIView(_ button: MenuButton, context: Context) {
        let coordinator = context.coordinator
        button.menu = menu()
        coordinator.primaryAction = primaryAction
        let binding = $isPressed
        coordinator.onPressed = { pressed in
            if binding.wrappedValue != pressed { binding.wrappedValue = pressed }
        }
    }

    @MainActor
    final class Coordinator {
        var primaryAction: (() -> Void)?
        var onPressed: ((Bool) -> Void)?
    }

    final class MenuButton: UIButton {
        var onHighlight: ((Bool) -> Void)?
        private let feedback = UIImpactFeedbackGenerator(style: .medium)

        override var isHighlighted: Bool {
            didSet {
                guard isHighlighted != oldValue else { return }
                if isHighlighted { feedback.prepare() }
                onHighlight?(isHighlighted)
            }
        }

        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
            super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
            feedback.impactOccurred()
            onHighlight?(false)
        }
    }
}

struct InteractionRow: View {
    let interaction: Interaction

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SymbolBadge(symbol: interaction.kind.symbol, tint: interaction.kind.tint)
                .overlay(alignment: .bottomTrailing) {
                    if let channel = interaction.channel {
                        ChannelLogo(channel: channel, size: 15)
                            .background(Circle().fill(.background).padding(-1.5))
                            .offset(x: 4, y: 4)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(interaction.title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(interaction.date.dayMonth), \(interaction.date.time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !interaction.note.isEmpty {
                    Text(interaction.note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct FamilyRow: View {
    let relation: FamilyRelation

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(contact: relation.other, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                DemoName(contact: relation.other, compact: true).font(.subheadline.weight(.semibold))
                Text(relation.label).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if relation.other.isFullContact {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(.rect)
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
