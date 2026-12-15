import SwiftUI
import SwiftData

struct ContactDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let contact: Contact

    @State private var showEditor = false
    @State private var showLog = false
    @State private var showBirthday = false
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
        .sheet(isPresented: $showBirthday) {
            BirthdaySheet(contact: contact)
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
        case ..<0: "Прострочено на \(RelativeDay.span(-days))"
        case 0: "Варто зв'язатися сьогодні"
        default: "Наступний зв'язок \(RelativeDay.phrase(days))"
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
                    withAnimation(.spring(duration: 0.4)) {
                        contact.logInteraction(contact.defaultInteractionKind, in: context)
                    }
                    try? context.save()
                    hapticTick += 1
                }
                QuickActionButton(title: "Записати", symbol: "square.and.pencil", tint: Brand.indigo) {
                    showLog = true
                }
                if let url = PhoneLinks.call(contact.phone) {
                    QuickActionButton(title: "Дзвінок", symbol: "phone.fill", tint: .blue) { openURL(url) }
                }
                if let url = PhoneLinks.telegram(contact.telegram) ?? PhoneLinks.sms(contact.phone) {
                    QuickActionButton(title: "Написати", symbol: "paperplane.fill", tint: Brand.blue) { openURL(url) }
                }
            }
        }
    }

    // MARK: - Cards

    private var rhythmCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Ритм спілкування", symbol: "metronome.fill")
            InfoRow(label: "Частота", value: frequencyText)
            InfoRow(label: "Останній зв'язок", value: lastContactText)
            if let due = contact.dueDate() {
                InfoRow(label: "Наступний", value: due.dayMonth)
            }
        }
        .card()
    }

    private var frequencyText: String {
        let text = FrequencyPreset.describe(days: contact.effectiveFrequencyDays)
        if let tag = contact.frequencySourceTag { return "\(text) (мітка «\(tag.displayName)»)" }
        return text
    }

    private var lastContactText: String {
        guard let last = contact.lastInteraction else { return "ще не записано" }
        let days = RelativeDay.daysBetween(last.date, .now)
        return "\(RelativeDay.phrase(-days).capitalizedFirst), \(last.kind.title.lowercased())"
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
        !contact.phone.isEmpty || !contact.email.isEmpty || !contact.telegram.isEmpty || !contact.customFields.isEmpty
    }

    private var contactInfoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle("Контакти", symbol: "person.text.rectangle.fill")
            if !contact.phone.isEmpty {
                LinkRow(label: "Телефон", value: contact.phone, url: PhoneLinks.call(contact.phone))
            }
            if !contact.email.isEmpty {
                LinkRow(label: "Email", value: contact.email, url: PhoneLinks.email(contact.email))
            }
            if !contact.telegram.isEmpty {
                LinkRow(label: "Telegram", value: contact.telegram, url: PhoneLinks.telegram(contact.telegram))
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
                if date.kind == .birthday {
                    Button { showBirthday = true } label: {
                        HStack {
                            row
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                } else {
                    row
                }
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
                parts.append("\(date.dateText(from: next)), триває зараз")
            } else {
                parts.append("\(date.dateText(from: next)), \(RelativeDay.phrase(RelativeDay.daysBetween(.now, next)))")
            }
            if date.kind == .birthday, let age = date.turningAge(on: next) {
                parts.append("виповнюється \(Plural.years(age))")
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

struct CardTitle: View {
    let title: String
    let symbol: String

    init(_ title: String, symbol: String) {
        self.title = title
        self.symbol = symbol
    }

    var body: some View {
        Label(title, systemImage: symbol)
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
            Text(label).foregroundStyle(.secondary)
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
                Text(title)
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

struct InteractionRow: View {
    let interaction: Interaction

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SymbolBadge(symbol: interaction.kind.symbol, tint: interaction.kind.tint)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(interaction.kind.title).font(.subheadline.weight(.semibold))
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
