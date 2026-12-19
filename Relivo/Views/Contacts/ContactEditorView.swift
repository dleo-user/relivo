import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Вибір частоти у формі.
enum FrequencyChoice: Hashable {
    /// Не задано: частота береться з міток.
    case none
    /// Вимкнено саме для цієї людини.
    case off
    case preset(Int)
    case custom
}

struct DateDraft: Identifiable {
    var id = UUID()
    var kind: ImportantDateKind = .anniversary
    var title = ""
    var date = Date()
    var yearKnown = true
    var repeatsYearly = true
    /// Подія на кілька днів: від `date` до `endDate` включно.
    var isRange = false
    var endDate = Date()

    /// Кількість днів події (1, якщо це один день).
    var durationDays: Int {
        guard isRange else { return 1 }
        return max(1, RelativeDay.daysBetween(date, endDate) + 1)
    }
}

struct MessengerDraft: Identifiable, Equatable {
    var messenger: Messenger
    var handle = ""
    var id: Messenger { messenger }
}

struct FieldDraft: Identifiable {
    var id = UUID()
    var label = ""
    var value = ""
}

/// Чернетка контакту: форма редагує її, а в базу зміни потрапляють лише після «Готово».
struct ContactDraft {
    var firstName = ""
    var lastName = ""
    var nickname = ""
    var photoData: Data?
    var phone = ""
    var email = ""
    /// Месенджери в порядку додавання.
    var messengers: [MessengerDraft] = []
    /// Головний месенджер; `nil` — перший у списку.
    var primaryMessenger: Messenger?
    var notes = ""
    var gender: Gender = .unspecified
    var frequency: FrequencyChoice = .none
    var customDays = 21
    var tagIDs: Set<UUID> = []
    var hasBirthday = false
    var birthday = Calendar.current.date(from: DateComponents(year: 1995, month: 1, day: 1)) ?? .now
    var birthdayYearKnown = true
    var otherDates: [DateDraft] = []
    var fields: [FieldDraft] = []
    var hadContactBefore = false
    var lastContactDate = Date()
    var lastContactKind: InteractionKind = .meeting
    var notificationsEnabled = true

    /// Telegram як окреме поле (для імпорту з адресної книги й родичів).
    var telegram: String {
        get { messengers.first { $0.messenger == .telegram }?.handle ?? "" }
        set {
            if let index = messengers.firstIndex(where: { $0.messenger == .telegram }) {
                messengers[index].handle = newValue
            } else if !newValue.isEmpty {
                messengers.append(MessengerDraft(messenger: .telegram, handle: newValue))
            }
        }
    }

    var isEmpty: Bool {
        [firstName, lastName, nickname].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    init() {}

    init(_ contact: Contact) {
        firstName = contact.firstName
        lastName = contact.lastName
        nickname = contact.nickname
        photoData = contact.photoData
        phone = contact.phone
        email = contact.email
        messengers = Messenger.ordered(raw: contact.messengerOrderRaw) {
            !contact.handle(for: $0).trimmingCharacters(in: .whitespaces).isEmpty
        }.map { MessengerDraft(messenger: $0, handle: contact.handle(for: $0)) }
        primaryMessenger = Messenger(rawValue: contact.primaryMessengerRaw)
        notes = contact.notes
        gender = contact.gender
        notificationsEnabled = contact.notificationsEnabled
        if contact.frequencyDays == 0 {
            frequency = .off
        } else if let days = contact.frequencyDays {
            if FrequencyPreset(rawValue: days) != nil {
                frequency = .preset(days)
            } else {
                frequency = .custom
                customDays = days
            }
        }
        tagIDs = Set(contact.tags.map(\.id))
        let calendar = Calendar.current
        if let b = contact.birthday {
            hasBirthday = true
            birthdayYearKnown = b.year != nil
            birthday = calendar.date(from: DateComponents(year: b.year ?? 2000, month: b.month, day: b.day)) ?? .now
        }
        otherDates = contact.importantDates
            .filter { $0.kind != .birthday }
            .map { d in
                let start = calendar.date(from: DateComponents(year: d.year ?? 2000, month: d.month, day: d.day)) ?? .now
                return DateDraft(
                    id: d.id,
                    kind: d.kind,
                    title: d.title,
                    date: start,
                    yearKnown: d.year != nil,
                    repeatsYearly: d.repeatsYearly,
                    isRange: d.isRange,
                    endDate: d.endDate(from: start, calendar: calendar)
                )
            }
        fields = contact.sortedCustomFields.map { FieldDraft(id: $0.id, label: $0.label, value: $0.value) }
    }
}

struct ContactEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\ContactTag.sortOrder), SortDescriptor(\ContactTag.name)]) private var allTags: [ContactTag]
    @Query(filter: #Predicate<Contact> { $0.isFullContact == true }) private var allContacts: [Contact]

    let contact: Contact?
    @State private var draft: ContactDraft
    @State private var photoItem: PhotosPickerItem?
    @State private var showNewTag = false
    @State private var newTagName = ""
    @FocusState private var nameFocused: Bool

    init(contact: Contact?, draft: ContactDraft? = nil) {
        self.contact = contact
        _draft = State(initialValue: draft ?? contact.map { ContactDraft($0) } ?? ContactDraft())
    }

    private var isNew: Bool { contact == nil }

    var body: some View {
        NavigationStack {
            Form {
                photoSection
                if isNew { importSection }
                if let duplicate = possibleDuplicate { duplicateSection(duplicate) }
                nameSection
                frequencySection
                tagsSection
                contactsSection
                messengersSection
                datesSection
                fieldsSection
                notesSection
                if isNew { lastContactSection }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "Новий контакт" : "Редагування")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово", systemImage: "checkmark") { save() }
                        .disabled(draft.isEmpty)
                }
            }
            .alert("Нова мітка", isPresented: $showNewTag) {
                TextField("Назва", text: $newTagName)
                Button("Скасувати", role: .cancel) { newTagName = "" }
                Button("Додати") { addTag() }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        withAnimation { draft.photoData = Self.downsized(data) }
                    }
                }
            }
            .onAppear {
                if isNew { nameFocused = true }
            }
        }
    }

    // MARK: - Sections

    private var photoSection: some View {
        Section {
            HStack {
                Spacer()
                VStack(spacing: 10) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        ZStack {
                            if let data = draft.photoData, let image = UIImage(data: data) {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else {
                                Brand.gradient
                                Image(systemName: "camera.fill")
                                    .font(.title)
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    if draft.photoData != nil {
                        Button("Прибрати фото", role: .destructive) {
                            withAnimation { draft.photoData = nil; photoItem = nil }
                        }
                        .font(.footnote)
                    } else {
                        Text("Додати фото").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .listRowBackground(Color.clear)
        }
    }

    private var importSection: some View {
        Section {
            Button {
                AddressBookPicker.shared.present { imported in
                    withAnimation { draft.absorb(imported) }
                }
            } label: {
                Label("Заповнити з адресної книги", systemImage: "book.closed.fill")
            }
        }
    }

    /// Людина з тим самим телефоном або ім'ям, що вже є в Relivo.
    private var possibleDuplicate: Contact? {
        guard isNew, !draft.isEmpty else { return nil }
        let digits = PhoneLinks.digits(draft.phone).filter(\.isNumber)
        let name = [draft.firstName, draft.lastName]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return allContacts.first { other in
            let otherDigits = PhoneLinks.digits(other.phone).filter(\.isNumber)
            if digits.count >= 7, otherDigits.count >= 7, digits.suffix(9) == otherDigits.suffix(9) { return true }
            return !name.isEmpty && other.plainName.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    private func duplicateSection(_ duplicate: Contact) -> some View {
        Section {
            Label("Схоже, «\(duplicate.displayName)» уже є в контактах", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.orange)
        }
    }

    private var nameSection: some View {
        Section {
            TextField("Ім'я", text: $draft.firstName)
                .textContentType(.givenName)
                .focused($nameFocused)
            TextField("Прізвище", text: $draft.lastName)
                .textContentType(.familyName)
            TextField("Як я звертаюся (необов'язково)", text: $draft.nickname)
            Picker("Стать", selection: $draft.gender) {
                ForEach(Gender.allCases) { Text($0.title).tag($0) }
            }
        } footer: {
            Text("Стать потрібна, щоб у родинному дереві писати «мама» чи «тато», «дружина» чи «чоловік».")
        }
    }

    private var frequencySection: some View {
        Section {
            Picker("Як часто спілкуватися", selection: $draft.frequency.animation()) {
                Text(inheritedFrequencyHint == nil ? L("Не задано") : L("Як у мітці")).tag(FrequencyChoice.none)
                ForEach(FrequencyPreset.allCases) { preset in
                    Text(preset.title).tag(FrequencyChoice.preset(preset.rawValue))
                }
                Text("Своя кількість днів").tag(FrequencyChoice.custom)
                if inheritedFrequencyHint != nil {
                    Text("Не нагадувати").tag(FrequencyChoice.off)
                }
            }
            if draft.frequency == .custom {
                Stepper("Кожні \(Plural.days(draft.customDays))", value: $draft.customDays, in: 1...365)
            }
            Toggle("Сповіщення", isOn: $draft.notificationsEnabled)
        } header: {
            Text("Ритм")
        } footer: {
            if draft.frequency == .none, let tagHint = inheritedFrequencyHint {
                Text(tagHint)
            } else if draft.frequency == .none {
                Text("Без частоти контакт не з'являтиметься в «Сьогодні». Частоту можна також задати для мітки.")
            }
        }
    }

    private var inheritedFrequencyHint: String? {
        let selected = allTags.filter { draft.tagIDs.contains($0.id) }
        guard let days = selected.compactMap(\.defaultFrequencyDays).min(),
              let tag = selected.first(where: { $0.defaultFrequencyDays == days }) else { return nil }
        return L("Частота береться з мітки «%@»: %@.", tag.displayName, FrequencyPreset.describe(days: days).lowercased())
    }

    private var tagsSection: some View {
        Section("Мітки") {
            FlowLayout(spacing: 8) {
                ForEach(allTags) { tag in
                    let selected = draft.tagIDs.contains(tag.id)
                    Button {
                        withAnimation(.snappy) {
                            if selected { draft.tagIDs.remove(tag.id) } else { draft.tagIDs.insert(tag.id) }
                        }
                    } label: {
                        TagChip(tag: tag, selected: selected)
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: selected)
                }
                Button {
                    showNewTag = true
                } label: {
                    // Не Label: у Form він отримує велику іконку рядка списку.
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                            .font(.caption2.weight(.bold))
                        Text("Нова")
                    }
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                    .fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Нова мітка")
            }
            .padding(.vertical, 4)
        }
    }

    private var contactsSection: some View {
        Section("Контакти") {
            TextField("Телефон", text: $draft.phone)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
            TextField("Email", text: $draft.email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    /// Головний: обраний вручну, інакше перший доданий.
    private var effectivePrimary: Messenger? {
        let filled = draft.messengers.map(\.messenger)
        if let p = draft.primaryMessenger, filled.contains(p) { return p }
        return filled.first
    }

    private var messengersSection: some View {
        Section {
            ForEach($draft.messengers) { $item in
                let isPrimary = effectivePrimary == item.messenger
                HStack(spacing: 12) {
                    MessengerLogo(messenger: item.messenger, size: 28)
                    TextField(item.messenger.placeholder, text: $item.handle)
                        .keyboardType(item.messenger == .telegram ? .default : .phonePad)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if draft.messengers.count > 1 {
                        Button {
                            withAnimation(.snappy) { draft.primaryMessenger = item.messenger }
                        } label: {
                            Image(systemName: isPrimary ? "star.fill" : "star")
                                .foregroundStyle(isPrimary ? Color.yellow : Color.secondary)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.selection, trigger: isPrimary)
                        .accessibilityLabel(isPrimary ? L("Головний месенджер") : L("Зробити головним"))
                    }
                }
            }
            .onDelete { draft.messengers.remove(atOffsets: $0) }
            let missing = Messenger.allCases.filter { m in !draft.messengers.contains { $0.messenger == m } }
            if !missing.isEmpty {
                Menu {
                    ForEach(missing) { messenger in
                        Button {
                            withAnimation {
                                let prefill = messenger == .telegram ? "" : draft.phone.trimmingCharacters(in: .whitespaces)
                                draft.messengers.append(MessengerDraft(messenger: messenger, handle: prefill))
                            }
                        } label: {
                            Label { Text(messenger.title) } icon: { MessengerLogo.menuImage(messenger) }
                        }
                    }
                } label: {
                    // На всю ширину рядка: інакше меню відкривалося лише торканням самого тексту.
                    Label("Додати месенджер", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
            }
        } header: {
            Text("Месенджери")
        } footer: {
            if draft.messengers.count > 1 {
                Text("Зірочка позначає головний месенджер: кнопка «Написати» відкриває його. Утримуйте «Написати» на картці, щоб обрати інший.")
            } else {
                Text("Кнопка «Написати» на картці відкриває головний месенджер. Головним стає перший доданий.")
            }
        }
    }

    private var datesSection: some View {
        Section("Важливі дати") {
            Toggle("День народження", isOn: $draft.hasBirthday.animation())
            if draft.hasBirthday {
                BirthdayDateFields(date: $draft.birthday, yearKnown: $draft.birthdayYearKnown)
            }
            ForEach($draft.otherDates) { $item in
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Подія", selection: $item.kind) {
                        ForEach(ImportantDateKind.allCases.filter { $0 != .birthday }) { kind in
                            Label(kind.title, systemImage: kind.symbol).tag(kind)
                        }
                    }
                    if item.kind == .custom {
                        TextField("Назва події", text: $item.title)
                    }
                    ImportantDateFields(draft: $item)
                }
            }
            .onDelete { draft.otherDates.remove(atOffsets: $0) }
            Button("Додати важливу дату", systemImage: "plus.circle.fill") {
                withAnimation { draft.otherDates.append(DateDraft()) }
            }
        }
    }

    private var fieldsSection: some View {
        Section {
            ForEach($draft.fields) { $field in
                HStack {
                    TextField("Назва", text: $field.label)
                        .frame(maxWidth: 120)
                        .foregroundStyle(.secondary)
                    Divider()
                    TextField("Значення", text: $field.value)
                }
            }
            .onDelete { draft.fields.remove(atOffsets: $0) }
            Button("Додати поле", systemImage: "plus.circle.fill") {
                withAnimation { draft.fields.append(FieldDraft()) }
            }
        } header: {
            Text("Додаткові поля")
        } footer: {
            Text("Наприклад: «Місто», «Улюблені страви», «Viber».")
        }
    }

    private var notesSection: some View {
        Section("Нотатки") {
            TextField("Що варто пам'ятати", text: $draft.notes, axis: .vertical)
                .lineLimit(3...10)
        }
    }

    private var lastContactSection: some View {
        Section {
            Toggle("Ми вже спілкувалися", isOn: $draft.hadContactBefore.animation())
            if draft.hadContactBefore {
                DatePicker("Коли востаннє", selection: $draft.lastContactDate, in: ...Date.now, displayedComponents: .date)
                Picker("Як", selection: $draft.lastContactKind) {
                    ForEach(InteractionKind.allCases) { Text($0.title).tag($0) }
                }
            }
        } footer: {
            Text("Від цієї дати Relivo порахує, коли зв'язатися наступного разу.")
        }
    }

    // MARK: - Actions

    private func addTag() {
        let name = newTagName.trimmingCharacters(in: .whitespacesAndNewlines)
        newTagName = ""
        guard !name.isEmpty else { return }
        if let existing = allTags.first(where: { !$0.isDemo && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            draft.tagIDs.insert(existing.id)
            return
        }
        let palette = ContactTag.palette
        let tag = ContactTag(
            name: name,
            colorHex: palette[allTags.count % palette.count],
            sortOrder: (allTags.map(\.sortOrder).max() ?? 0) + 1
        )
        context.insert(tag)
        withAnimation(.snappy) { draft.tagIDs.insert(tag.id) }
    }

    private func save() {
        let calendar = Calendar.current
        let target: Contact
        if let contact {
            target = contact
        } else {
            target = Contact()
            context.insert(target)
        }

        target.firstName = draft.firstName.trimmingCharacters(in: .whitespaces)
        target.lastName = draft.lastName.trimmingCharacters(in: .whitespaces)
        target.nickname = draft.nickname.trimmingCharacters(in: .whitespaces)
        target.photoData = draft.photoData
        target.phone = draft.phone.trimmingCharacters(in: .whitespaces)
        target.email = draft.email.trimmingCharacters(in: .whitespaces)
        for messenger in Messenger.allCases {
            let value = draft.messengers.first { $0.messenger == messenger }?.handle.trimmingCharacters(in: .whitespaces) ?? ""
            target.setHandle(value, for: messenger)
        }
        let filled = draft.messengers.filter { !$0.handle.trimmingCharacters(in: .whitespaces).isEmpty }.map(\.messenger)
        target.messengerOrderRaw = filled.map(\.rawValue).joined(separator: ",")
        if let primary = draft.primaryMessenger, filled.contains(primary) {
            target.primaryMessengerRaw = primary.rawValue
        } else {
            target.primaryMessengerRaw = ""
        }
        target.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        target.gender = draft.gender
        target.notificationsEnabled = draft.notificationsEnabled
        switch draft.frequency {
        case .none: target.frequencyDays = nil
        case .off: target.frequencyDays = 0
        case .preset(let days): target.frequencyDays = days
        case .custom: target.frequencyDays = draft.customDays
        }
        target.tags = allTags.filter { draft.tagIDs.contains($0.id) }

        // День народження
        let existingBirthday = target.birthday
        if draft.hasBirthday {
            let c = calendar.dateComponents([.year, .month, .day], from: draft.birthday)
            let year = draft.birthdayYearKnown ? c.year : nil
            if let b = existingBirthday {
                b.day = c.day ?? 1
                b.month = c.month ?? 1
                b.year = year
            } else {
                let b = ImportantDate(kindRaw: ImportantDateKind.birthday.rawValue, day: c.day ?? 1, month: c.month ?? 1, year: year)
                context.insert(b)
                target.importantDates.append(b)
            }
        } else if let existingBirthday {
            context.delete(existingBirthday)
        }

        // Інші дати
        let keptDateIDs = Set(draft.otherDates.map(\.id))
        for date in target.importantDates where date.kind != .birthday && !keptDateIDs.contains(date.id) {
            context.delete(date)
        }
        for item in draft.otherDates {
            let model: ImportantDate
            if let existing = target.importantDates.first(where: { $0.id == item.id }) {
                model = existing
            } else {
                model = ImportantDate(kindRaw: item.kind.rawValue, day: 1, month: 1, year: nil)
                model.id = item.id
                context.insert(model)
                target.importantDates.append(model)
            }
            item.apply(to: model, calendar: calendar)
        }

        // Додаткові поля
        let fieldDrafts = draft.fields.filter { !$0.label.trimmingCharacters(in: .whitespaces).isEmpty || !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        let keptFieldIDs = Set(fieldDrafts.map(\.id))
        for field in target.customFields where !keptFieldIDs.contains(field.id) {
            context.delete(field)
        }
        for (index, item) in fieldDrafts.enumerated() {
            let model: CustomField
            if let existing = target.customFields.first(where: { $0.id == item.id }) {
                model = existing
            } else {
                model = CustomField(label: "", value: "", sortOrder: index)
                model.id = item.id
                context.insert(model)
                target.customFields.append(model)
            }
            model.label = item.label.trimmingCharacters(in: .whitespaces)
            model.value = item.value.trimmingCharacters(in: .whitespaces)
            model.sortOrder = index
        }

        if contact == nil && draft.hadContactBefore {
            target.logInteraction(draft.lastContactKind, date: draft.lastContactDate, in: context)
        }

        try? context.save()
        Haptics.success()
        dismiss()
    }

    /// Стискає фото до ~600 px, щоб база лишалася легкою.
    static func downsized(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let maxSide: CGFloat = 600
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = image.preparingThumbnail(of: size) ?? image
        return resized.jpegData(compressionQuality: 0.85)
    }
}
