import SwiftUI
import SwiftData
import UIKit

/// Додавання родича в порожнє місце дерева: існуючий контакт, адресна книга або просто ім'я.
struct AddRelativeSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let slot: EmptySlot

    @State private var partnerStatus: PartnerStatus = .spouse
    @State private var customLabel = ""

    private static let labelSuggestions = [
        L("Тітка"), L("Дядько"), L("Двоюрідна сестра"), L("Двоюрідний брат"), L("Племінниця"), L("Племінник"),
        L("Хрещена"), L("Хрещений"), L("Теща"), L("Тесть"), L("Свекруха"), L("Свекор"), L("Невістка"), L("Зять"),
    ]
    @State private var path: [Step] = []
    @State private var importedDraft = ContactDraft()

    enum Step: Hashable {
        case existing
        case newRecord
        case imported
    }

    private var seedDraft: ContactDraft {
        var draft = ContactDraft()
        draft.gender = slot.gender
        if slot.role == .child || slot.role == .sibling {
            draft.lastName = slot.anchor.lastName
        }
        return draft
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                if slot.role == .partner {
                    Section("Стосунки") {
                        Picker("Хто це", selection: $partnerStatus) {
                            ForEach(PartnerStatus.allCases) { status in
                                Text(status.label(for: .unspecified)).tag(status)
                            }
                        }
                    }
                }
                if slot.role == .other {
                    Section {
                        TextField("Ким доводиться (наприклад, тітка)", text: $customLabel)
                        FlowLayout(spacing: 6) {
                            ForEach(Self.labelSuggestions, id: \.self) { suggestion in
                                Button {
                                    customLabel = suggestion
                                } label: {
                                    TagChip(name: suggestion, color: Brand.indigo, selected: customLabel == suggestion)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    } header: {
                        Text("Хто це")
                    } footer: {
                        Text("Підпис можна написати будь-який або вибрати готовий.")
                    }
                }
                Section {
                    NavigationLink(value: Step.existing) {
                        Label("Вибрати з моїх контактів", systemImage: "person.crop.circle.badge.checkmark")
                    }
                    Button {
                        AddressBookPicker.shared.present { draft in
                            var merged = draft
                            if merged.gender == .unspecified { merged.gender = slot.gender }
                            importedDraft = merged
                            path.append(.imported)
                        }
                    } label: {
                        Label("З адресної книги iPhone", systemImage: "book.closed.fill")
                    }
                    NavigationLink(value: Step.newRecord) {
                        Label("Просто ім'я", systemImage: "character.cursor.ibeam")
                    }
                } header: {
                    Text("Звідки взяти")
                } footer: {
                    Text("«Просто ім'я» — легкий запис для дерева: ім'я, дата народження й нотатка. Його будь-коли можна зробити повним контактом.")
                }
            }
            .navigationTitle("Додати: \(slot.title.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .existing:
                    ExistingContactPicker(excluded: excludedIDs, onPick: link)
                case .newRecord:
                    RelativeFormView(draft: seedDraft, isFullContact: false, onSave: link)
                case .imported:
                    RelativeFormView(draft: importedDraft, isFullContact: true, onSave: link)
                }
            }
        }
    }

    private var resolvedLabel: String {
        let trimmed = customLabel.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? L("Родич") : trimmed.capitalizedFirst
    }

    private var excludedIDs: Set<UUID> {
        Set([slot.anchor.id] + slot.anchor.familyRelations.map(\.other.id))
    }

    private func link(_ relative: Contact) {
        FamilyActions.connect(
            slot.anchor,
            to: relative,
            as: slot.role,
            partnerStatus: slot.role == .partner ? partnerStatus : nil,
            customLabel: slot.role == .other ? resolvedLabel : nil,
            suggestedGender: slot.gender,
            in: context
        )
        Haptics.success()
        dismiss()
    }
}

/// Вибір людини, яка вже є в Relivo.
struct ExistingContactPicker: View {
    @Query private var all: [Contact]
    let excluded: Set<UUID>
    let onPick: (Contact) -> Void

    @State private var search = ""

    private var filtered: [Contact] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return all
            .filter { !excluded.contains($0.id) }
            .filter { query.isEmpty || $0.displayName.localizedStandardContains(query) }
            .sorted { lhs, rhs in
                if lhs.isFullContact != rhs.isFullContact { return lhs.isFullContact }
                return lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
            }
    }

    var body: some View {
        let list = filtered
        List(list) { contact in
            Button {
                onPick(contact)
            } label: {
                HStack(spacing: 12) {
                    AvatarView(contact: contact, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        DemoName(contact: contact).font(.headline)
                        if !contact.isFullContact {
                            Text("Запис у родинному дереві").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .overlay {
            if list.isEmpty {
                if search.isEmpty {
                    ContentUnavailableView("Немає кого вибрати", systemImage: "person.2.slash", description: Text("Додайте людину з адресної книги або просто за ім'ям."))
                } else {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .searchable(text: $search, prompt: "Ім'я")
        .navigationTitle("Мої контакти")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Форма простого запису (або нового родича з адресної книги).
struct RelativeFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let existing: Contact?
    let onSave: (Contact) -> Void

    @State private var draft: ContactDraft
    @State private var isFullContact: Bool
    @FocusState private var nameFocused: Bool

    init(existing: Contact) {
        self.existing = existing
        self.onSave = { _ in }
        _draft = State(initialValue: ContactDraft(existing))
        _isFullContact = State(initialValue: existing.isFullContact)
    }

    init(draft: ContactDraft, isFullContact: Bool, onSave: @escaping (Contact) -> Void) {
        self.existing = nil
        self.onSave = onSave
        _draft = State(initialValue: draft)
        _isFullContact = State(initialValue: isFullContact)
    }

    var body: some View {
        Form {
            if draft.photoData != nil || !draft.phone.isEmpty {
                Section {
                    HStack(spacing: 12) {
                        if let data = draft.photoData, let image = UIImage(data: data) {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: 48, height: 48)
                                .clipShape(Circle())
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("З адресної книги").font(.subheadline.weight(.semibold))
                            if !draft.phone.isEmpty {
                                Text(draft.phone).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            Section {
                TextField("Ім'я", text: $draft.firstName)
                    .textContentType(.givenName)
                    .focused($nameFocused)
                TextField("Прізвище", text: $draft.lastName)
                    .textContentType(.familyName)
                Picker("Стать", selection: $draft.gender) {
                    ForEach(Gender.allCases) { Text($0.title).tag($0) }
                }
            }
            Section("Дата народження") {
                Toggle("Відома", isOn: $draft.hasBirthday.animation())
                if draft.hasBirthday {
                    BirthdayDateFields(date: $draft.birthday, yearKnown: $draft.birthdayYearKnown)
                }
            }
            Section("Нотатка") {
                TextField("Що варто пам'ятати", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...8)
            }
            if existing == nil {
                Section {
                    Toggle("Повноцінний контакт", isOn: $isFullContact)
                } footer: {
                    Text("Повноцінний контакт з'являється в «Контактах», має історію спілкування й нагадування. Простий запис видно лише в родинному дереві.")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(existing == nil ? "Новий родич" : "Запис")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if existing != nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово", systemImage: "checkmark") { save() }
                    .disabled(draft.isEmpty)
            }
        }
        .onAppear {
            if existing == nil && draft.firstName.isEmpty { nameFocused = true }
        }
    }

    private func save() {
        let target: Contact
        if let existing {
            target = existing
        } else {
            target = Contact(isFullContact: isFullContact)
            context.insert(target)
            target.phone = draft.phone
            target.email = draft.email
            target.telegram = draft.telegram
            target.photoData = draft.photoData
        }
        target.firstName = draft.firstName.trimmingCharacters(in: .whitespaces)
        target.lastName = draft.lastName.trimmingCharacters(in: .whitespaces)
        target.gender = draft.gender
        target.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        target.setBirthday(draft.hasBirthday ? draft.birthday : nil, yearKnown: draft.birthdayYearKnown, in: context)
        try? context.save()
        if existing != nil {
            dismiss()
        } else {
            onSave(target)
        }
    }
}
