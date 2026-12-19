import SwiftUI
import SwiftData

/// Запис взаємодії з вибором типу, дати й коментарем.
struct LogInteractionSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let contact: Contact
    @State private var kind: InteractionKind
    @State private var date = Date()
    @State private var note = ""

    /// Аркуш після дзвінка з Relivo: питає підсумок розмови.
    var isCallSummary = false
    /// Коли почався дзвінок (для запису).
    var callStartedAt: Date?

    init(contact: Contact) {
        self.contact = contact
        _kind = State(initialValue: contact.defaultInteractionKind)
    }

    init(callSummaryFor contact: Contact, startedAt: Date) {
        self.contact = contact
        self.isCallSummary = true
        self.callStartedAt = startedAt
        _kind = State(initialValue: .call)
        _date = State(initialValue: startedAt)
    }

    var body: some View {
        NavigationStack {
            Form {
                if isCallSummary {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Як пройшла розмова?", systemImage: "phone.connection.fill")
                                .font(.headline)
                                .foregroundStyle(.green)
                            Text("Запишіть коротко, про що говорили, щоб наступного разу пам'ятати.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 0, trailing: 4))
                    }
                }

                Section {
                    HStack(spacing: 8) {
                        ForEach(InteractionKind.allCases) { option in
                            KindButton(kind: option, selected: option == kind) {
                                withAnimation(.snappy) { kind = option }
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    .listRowBackground(Color.clear)
                    .sensoryFeedback(.selection, trigger: kind)
                }

                Section {
                    DatePicker("Коли", selection: $date, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                    TextField(isCallSummary ? L("Підсумок: про що домовилися, що важливо") : L("Про що говорили?"), text: $note, axis: .vertical)
                        .lineLimit(3...8)
                }

                if isCallSummary {
                    Section {
                        Button("Не додзвонився", systemImage: "phone.down.fill", role: .destructive) {
                            Haptics.tap()
                            dismiss()
                        }
                    } footer: {
                        Text("Нічого не запишеться. Relivo питає про підсумок після кожного дзвінка, зробленого із застосунку.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(BrandBackground())
            .navigationTitle(contact.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти", systemImage: "checkmark") { save() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        contact.logInteraction(kind, date: date, note: note.trimmingCharacters(in: .whitespacesAndNewlines), in: context)
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

private struct KindButton: View {
    let kind: InteractionKind
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: kind.symbol)
                    .font(.title3)
                    .symbolEffect(.bounce, value: selected)
                Text(kind.title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? .white : kind.tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(selected ? kind.tint : kind.tint.opacity(0.14), in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
