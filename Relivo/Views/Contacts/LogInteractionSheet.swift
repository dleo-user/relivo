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
    @State private var channel: MessageChannel?

    /// Аркуш після кнопки «Зв'язався»: питає, як саме і про що.
    var isQuickCheckIn = false

    /// Аркуш після дзвінка з Relivo: питає підсумок розмови.
    var isCallSummary = false
    /// Коли почався дзвінок (для запису).
    var callStartedAt: Date?

    init(contact: Contact, quickCheckIn: Bool = false) {
        self.contact = contact
        self.isQuickCheckIn = quickCheckIn
        let last = contact.lastInteraction
        _kind = State(initialValue: contact.defaultInteractionKind)
        _channel = State(initialValue: last?.kind == .message ? (last?.channel ?? Self.defaultChannel(contact)) : Self.defaultChannel(contact))
    }

    /// Канал за замовчуванням: головний месенджер, а без нього — нічого.
    private static func defaultChannel(_ contact: Contact) -> MessageChannel? {
        contact.primaryMessenger.map(MessageChannel.init)
    }

    /// Месенджери людини (або всі, якщо не додано жодного) і SMS.
    private var channelOptions: [MessageChannel] {
        let own = contact.messengers.map(MessageChannel.init)
        let base = own.isEmpty ? Messenger.allCases.map(MessageChannel.init) : own
        return base + [.sms]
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

                if isQuickCheckIn {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Як ви зв'язалися?", systemImage: "checkmark.circle.fill")
                                .font(.headline)
                                .foregroundStyle(.green)
                            Text("Оберіть спосіб і, за бажання, коротко запишіть, про що говорили.")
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

                if kind == .message {
                    Section("Де писали") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(channelOptions) { option in
                                    ChannelChip(channel: option, selected: option == channel) {
                                        withAnimation(.snappy) { channel = channel == option ? nil : option }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .sensoryFeedback(.selection, trigger: channel)
                    }
                    .transition(.opacity)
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
        contact.logInteraction(kind, channel: kind == .message ? channel : nil, date: date, note: note.trimmingCharacters(in: .whitespacesAndNewlines), in: context)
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

private struct ChannelChip: View {
    let channel: MessageChannel
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                ChannelLogo(channel: channel, size: 20)
                Text(channel.title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? Color.blue.opacity(0.18) : Color.secondary.opacity(0.1), in: .capsule)
            .overlay {
                Capsule().strokeBorder(selected ? Color.blue : .clear, lineWidth: 1.5)
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
