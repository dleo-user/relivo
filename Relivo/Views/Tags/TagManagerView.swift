import SwiftUI
import SwiftData

struct TagManagerView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\ContactTag.sortOrder), SortDescriptor(\ContactTag.name)]) private var tags: [ContactTag]
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            List {
                if tags.isEmpty {
                    ContentUnavailableView {
                        Label("Ще немає міток", systemImage: "tag")
                    } description: {
                        Text("Мітки допомагають групувати людей: «Близькі друзі», «Робота», «Університет». Для мітки можна задати частоту зв'язку.")
                    } actions: {
                        Button("Створити мітку") { showNew = true }
                            .buttonStyle(.glassProminent)
                    }
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(tags) { tag in
                        NavigationLink {
                            TagEditorView(tag: tag)
                        } label: {
                            TagRow(tag: tag)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { context.delete(tags[index]) }
                        try? context.save()
                        Haptics.warning()
                    }
                    .onMove(perform: move)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BrandBackground())
            .navigationTitle("Мітки")
            .toolbar {
                if !tags.isEmpty {
                    ToolbarItem(placement: .topBarLeading) { EditButton() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Нова мітка", systemImage: "plus") { showNew = true }
                }
            }
            .sheet(isPresented: $showNew) {
                NavigationStack { TagEditorView(tag: nil) }
            }
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = tags
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, tag) in ordered.enumerated() { tag.sortOrder = index }
        try? context.save()
    }
}

struct TagRow: View {
    let tag: ContactTag

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(tag.color).frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                DemoName(tag: tag).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var subtitle: String {
        let count = tag.contacts.filter(\.isFullContact).count
        var parts = [Plural.people(count)]
        if let days = tag.defaultFrequencyDays { parts.append(FrequencyPreset.describe(days: days).lowercased()) }
        return parts.joined(separator: " · ")
    }
}

/// Створення, перейменування, колір, частота, злиття й видалення мітки.
struct TagEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\ContactTag.sortOrder), SortDescriptor(\ContactTag.name)]) private var allTags: [ContactTag]

    let tag: ContactTag?
    @State private var name: String
    @State private var colorHex: String
    @State private var frequency: FrequencyChoice
    @State private var customDays: Int
    @State private var confirmDelete = false

    init(tag: ContactTag?) {
        self.tag = tag
        _name = State(initialValue: tag?.name ?? "")
        _colorHex = State(initialValue: tag?.colorHex ?? ContactTag.palette[0])
        let days = tag?.defaultFrequencyDays
        if let days {
            _frequency = State(initialValue: FrequencyPreset(rawValue: days) != nil ? .preset(days) : .custom)
            _customDays = State(initialValue: days)
        } else {
            _frequency = State(initialValue: .none)
            _customDays = State(initialValue: 21)
        }
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    TagChip(name: name.isEmpty ? L("Мітка") : name, color: Color(hex: colorHex) ?? Brand.indigo, selected: true)
                        .scaleEffect(1.3)
                        .animation(.snappy, value: colorHex)
                    Spacer()
                }
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            Section("Назва") {
                TextField("Наприклад, «Близькі друзі»", text: $name)
            }
            Section("Колір") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                    ForEach(ContactTag.palette, id: \.self) { hex in
                        let color = Color(hex: hex) ?? .gray
                        Button {
                            colorHex = hex
                        } label: {
                            Circle()
                                .fill(color)
                                .frame(width: 36, height: 36)
                                .overlay {
                                    if hex == colorHex {
                                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.selection, trigger: colorHex)
                    }
                }
                .padding(.vertical, 6)
            }
            Section {
                Picker("Частота за замовчуванням", selection: $frequency.animation()) {
                    Text("Не задано").tag(FrequencyChoice.none)
                    ForEach(FrequencyPreset.allCases) { preset in
                        Text(preset.title).tag(FrequencyChoice.preset(preset.rawValue))
                    }
                    Text("Своя кількість днів").tag(FrequencyChoice.custom)
                }
                if frequency == .custom {
                    Stepper("Кожні \(Plural.days(customDays))", value: $customDays, in: 1...365)
                }
            } footer: {
                Text("Діє для людей з цією міткою, яким не задано власну частоту.")
            }
            if let tag {
                let others = allTags.filter { $0.id != tag.id }
                Section {
                    if !others.isEmpty {
                        Menu {
                            ForEach(others) { other in
                                Button(other.displayName) { merge(tag, into: other) }
                            }
                        } label: {
                            Label("Об'єднати з іншою міткою", systemImage: "arrow.triangle.merge")
                        }
                    }
                    Button("Видалити мітку", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .navigationTitle(tag == nil ? "Нова мітка" : "Мітка")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if tag == nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", systemImage: "xmark") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово", systemImage: "checkmark") { save() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .confirmationDialog("Видалити мітку?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Видалити", role: .destructive) {
                if let tag { deleteAfterDismiss(tag) }
            }
        } message: {
            Text("Контакти залишаться, з них лише зникне ця мітка.")
        }
    }

    private func save() {
        let target: ContactTag
        if let tag {
            target = tag
        } else {
            target = ContactTag(name: "", colorHex: colorHex, sortOrder: (allTags.map(\.sortOrder).max() ?? 0) + 1)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.colorHex = colorHex
        switch frequency {
        case .none, .off: target.defaultFrequencyDays = nil
        case .preset(let days): target.defaultFrequencyDays = days
        case .custom: target.defaultFrequencyDays = customDays
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }

    private func merge(_ source: ContactTag, into target: ContactTag) {
        for contact in source.contacts where !contact.tags.contains(target) {
            contact.tags.append(target)
        }
        deleteAfterDismiss(source)
    }

    /// Спершу закриваємо екран, потім видаляємо, щоб він не читав уже видалену мітку.
    private func deleteAfterDismiss(_ target: ContactTag) {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            context.delete(target)
            try? context.save()
        }
    }
}
