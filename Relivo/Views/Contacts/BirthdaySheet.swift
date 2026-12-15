import SwiftUI
import SwiftData

/// Швидке додавання або зміна дня народження просто з картки контакту,
/// без відкриття повного редактора.
struct BirthdaySheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let contact: Contact

    @State private var date: Date
    @State private var yearKnown: Bool
    @State private var confirmRemove = false

    init(contact: Contact) {
        self.contact = contact
        let calendar = Calendar.current
        if let b = contact.birthday {
            _yearKnown = State(initialValue: b.year != nil)
            _date = State(initialValue: calendar.date(from: DateComponents(year: b.year ?? 2000, month: b.month, day: b.day)) ?? .now)
        } else {
            _yearKnown = State(initialValue: true)
            _date = State(initialValue: calendar.date(from: DateComponents(year: 1995, month: 1, day: 1)) ?? .now)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    BirthdayDateFields(date: $date, yearKnown: $yearKnown)
                } footer: {
                    Text("Relivo нагадає про день народження заздалегідь.")
                }
                if contact.birthday != nil {
                    Section {
                        Button("Прибрати день народження", role: .destructive) { confirmRemove = true }
                    }
                }
            }
            .navigationTitle("День народження")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти", systemImage: "checkmark") { save() }
                }
            }
            .confirmationDialog("Прибрати день народження?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Прибрати", role: .destructive) { remove() }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let year = yearKnown ? c.year : nil
        if let b = contact.birthday {
            b.day = c.day ?? 1
            b.month = c.month ?? 1
            b.year = year
        } else {
            let b = ImportantDate(kindRaw: ImportantDateKind.birthday.rawValue, day: c.day ?? 1, month: c.month ?? 1, year: year)
            context.insert(b)
            contact.importantDates.append(b)
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }

    private func remove() {
        if let b = contact.birthday { context.delete(b) }
        try? context.save()
        Haptics.warning()
        dismiss()
    }
}
