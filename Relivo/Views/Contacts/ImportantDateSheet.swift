import SwiftUI
import SwiftData

/// Додавання або зміна будь-якої важливої дати (річниця, іменини, своя подія)
/// просто з картки контакту.
struct ImportantDateSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let contact: Contact
    /// `nil` — нова дата.
    let existing: ImportantDate?

    @State private var draft: DateDraft
    @State private var confirmRemove = false
    @FocusState private var titleFocused: Bool

    /// Готові назви для своєї події, щоб не набирати вручну.
    private static let suggestions = [L("Весілля"), L("Знайомство"), L("День ангела"), L("Випускний"), L("Новосілля"), L("Річниця стосунків")]

    init(contact: Contact, existing: ImportantDate? = nil) {
        self.contact = contact
        self.existing = existing
        let calendar = Calendar.current
        if let d = existing {
            let start = calendar.date(from: DateComponents(year: d.year ?? 2000, month: d.month, day: d.day)) ?? .now
            _draft = State(initialValue: DateDraft(
                id: d.id,
                kind: d.kind,
                title: d.title,
                date: start,
                yearKnown: d.year != nil,
                repeatsYearly: d.repeatsYearly,
                isRange: d.isRange,
                endDate: d.endDate(from: start, calendar: calendar)
            ))
        } else {
            var item = DateDraft()
            item.kind = .custom
            _draft = State(initialValue: item)
        }
    }

    private var canSave: Bool {
        draft.kind != .custom || !draft.title.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Тип", selection: $draft.kind.animation()) {
                        ForEach(ImportantDateKind.allCases.filter { $0 != .birthday }) { kind in
                            Label(kind.title, systemImage: kind.symbol).tag(kind)
                        }
                    }
                    if draft.kind == .custom {
                        TextField("Назва події", text: $draft.title)
                            .focused($titleFocused)
                    }
                } footer: {
                    if draft.kind == .custom {
                        suggestionChips
                    }
                }

                Section {
                    ImportantDateFields(draft: $draft)
                } footer: {
                    Text("Relivo нагадає про подію заздалегідь, як і про дні народження.")
                }

                if existing != nil {
                    Section {
                        Button("Видалити дату", role: .destructive) { confirmRemove = true }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Нова дата" : "Важлива дата")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти", systemImage: "checkmark") { save() }
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("Видалити цю дату?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Видалити", role: .destructive) { remove() }
            }
            .onAppear {
                if existing == nil { titleFocused = true }
            }
        }
        .presentationDetents([.large])
    }

    private var suggestionChips: some View {
        FlowLayout(spacing: 6) {
            ForEach(Self.suggestions, id: \.self) { title in
                Button {
                    withAnimation(.snappy) { draft.title = title }
                    Haptics.tap()
                } label: {
                    Text(title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(draft.title == title ? Color.white : Color.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(draft.title == title ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(.tertiarySystemFill)), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
    }

    private func save() {
        let model: ImportantDate
        if let existing {
            model = existing
        } else {
            model = ImportantDate(kindRaw: draft.kind.rawValue, day: 1, month: 1, year: nil)
            model.id = draft.id
            context.insert(model)
            contact.importantDates.append(model)
        }
        draft.apply(to: model)
        try? context.save()
        Haptics.success()
        dismiss()
    }

    private func remove() {
        if let existing { context.delete(existing) }
        try? context.save()
        Haptics.warning()
        dismiss()
    }
}

/// Поля дати події: рік відомий чи ні, кілька днів, щороку.
struct ImportantDateFields: View {
    @Binding var draft: DateDraft

    var body: some View {
        if draft.isRange {
            DatePicker("Від", selection: $draft.date, displayedComponents: .date)
            DatePicker("До", selection: $draft.endDate, in: draft.date..., displayedComponents: .date)
        } else {
            BirthdayDateFields(date: $draft.date, yearKnown: Binding {
                draft.yearKnown
            } set: { known in
                draft.yearKnown = known
                // Без року подія може бути лише щорічною.
                if !known { draft.repeatsYearly = true }
            })
        }
        Toggle("Кілька днів", isOn: Binding {
            draft.isRange
        } set: { isOn in
            withAnimation {
                if isOn {
                    draft.yearKnown = true
                    if draft.endDate <= draft.date {
                        draft.endDate = Calendar.current.date(byAdding: .day, value: 1, to: draft.date) ?? draft.date
                    }
                }
                draft.isRange = isOn
            }
        })
        .onChange(of: draft.date) {
            if draft.endDate < draft.date { draft.endDate = draft.date }
        }
        if draft.yearKnown || draft.isRange {
            Toggle("Щороку", isOn: $draft.repeatsYearly)
        }
    }
}

extension DateDraft {
    /// Переносить чернетку в збережену дату.
    func apply(to model: ImportantDate, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let known = yearKnown || isRange
        model.kind = kind
        model.title = kind == .custom ? title.trimmingCharacters(in: .whitespaces) : ""
        model.day = c.day ?? 1
        model.month = c.month ?? 1
        model.year = known ? c.year : nil
        model.repeatsYearly = known ? repeatsYearly : true
        model.durationDays = durationDays
    }
}
