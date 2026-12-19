import SwiftUI
import SwiftData

struct ContactsListView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Contact> { $0.isFullContact == true }) private var contacts: [Contact]
    @Query(sort: [SortDescriptor(\ContactTag.sortOrder), SortDescriptor(\ContactTag.name)]) private var tags: [ContactTag]

    @State private var search = ""
    @State private var selectedTagIDs: Set<UUID> = []
    @State private var groupByTags = false
    @State private var showAddContact = false
    @State private var importedDraft: ImportedDraft?
    @State private var pendingDelete: Contact?
    @Namespace private var zoom

    private var filtered: [Contact] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return contacts
            .filter { contact in
                selectedTagIDs.isEmpty || contact.tags.contains { selectedTagIDs.contains($0.id) }
            }
            .filter { contact in
                guard !query.isEmpty else { return true }
                return contact.displayName.localizedStandardContains(query)
                    || contact.nickname.localizedStandardContains(query)
                    || contact.notes.localizedStandardContains(query)
                    || contact.tags.contains { $0.name.localizedStandardContains(query) }
            }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        let list = filtered

        NavigationStack {
            List {
                if !tags.isEmpty {
                    Section {
                        tagFilter
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                            .listRowBackground(Color.clear)
                    }
                }

                if contacts.isEmpty {
                    Section {
                        FirstLaunchView(onAdd: { showAddContact = true })
                            .listRowBackground(Color.clear)
                    }
                } else if list.isEmpty {
                    Section {
                        if search.trimmingCharacters(in: .whitespaces).isEmpty {
                            ContentUnavailableView {
                                Label("Нікого з такими мітками", systemImage: "tag.slash")
                            } description: {
                                Text("Виберіть інші мітки або покажіть усіх.")
                            } actions: {
                                Button("Показати всіх") {
                                    withAnimation(.snappy) { selectedTagIDs.removeAll() }
                                }
                                .buttonStyle(.glass)
                            }
                            .listRowBackground(Color.clear)
                        } else {
                            ContentUnavailableView.search(text: search)
                                .listRowBackground(Color.clear)
                        }
                    }
                } else if groupByTags {
                    groupedSections(list)
                } else {
                    Section {
                        ForEach(list) { contact in row(contact) }
                    } footer: {
                        Text(Plural.people(list.count))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(BrandBackground())
            .animation(.spring(duration: 0.35), value: list.map(\.id))
            .navigationTitle("Контакти")
            .searchable(text: $search, prompt: "Ім'я, мітка або нотатка")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(.spring) { groupByTags.toggle() }
                    } label: {
                        Label("Групувати за мітками", systemImage: groupByTags ? "rectangle.stack.fill" : "rectangle.stack")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .sensoryFeedback(.selection, trigger: groupByTags)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    AddContactMenu(showNew: $showAddContact, imported: $importedDraft)
                }
            }
            .navigationDestination(for: Contact.self) { contact in
                ContactDetailView(contact: contact)
                    .navigationTransition(.zoom(sourceID: contact.id, in: zoom))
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
            .confirmationDialog(
                "Видалити \(pendingDelete?.displayName ?? L("контакт"))?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible,
                presenting: pendingDelete
            ) { contact in
                Button("Видалити", role: .destructive) {
                    withAnimation(.spring(duration: 0.35)) { context.delete(contact) }
                    try? context.save()
                    Haptics.warning()
                    pendingDelete = nil
                }
            } message: { _ in
                Text("Історію спілкування і важливі дати також буде видалено.")
            }
        }
    }

    /// Фільтр за мітками: скляні капсули над списком, які зливаються між собою.
    private var tagFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if !selectedTagIDs.isEmpty {
                        Button {
                            withAnimation(.snappy) { selectedTagIDs.removeAll() }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(9)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .accessibilityLabel("Скинути фільтр")
                        .transition(.scale.combined(with: .opacity))
                    }
                    ForEach(tags) { tag in
                        let selected = selectedTagIDs.contains(tag.id)
                        Button {
                            withAnimation(.snappy) {
                                if selected { selectedTagIDs.remove(tag.id) } else { selectedTagIDs.insert(tag.id) }
                            }
                        } label: {
                            DemoName(tag: tag, compact: true)
                                .font(.footnote.weight(.semibold))
                                .lineLimit(1)
                                .foregroundStyle(selected ? Color.white : tag.color)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(
                            selected ? Glass.regular.tint(tag.color).interactive() : Glass.regular.tint(tag.color.opacity(0.10)).interactive(),
                            in: .capsule
                        )
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
        }
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: selectedTagIDs)
    }

    @ViewBuilder
    private func groupedSections(_ list: [Contact]) -> some View {
        let visibleTags = selectedTagIDs.isEmpty ? tags : tags.filter { selectedTagIDs.contains($0.id) }
        ForEach(visibleTags) { tag in
            let members = list.filter { $0.tags.contains(tag) }
            if !members.isEmpty {
                Section {
                    ForEach(members) { contact in row(contact) }
                } header: {
                    HStack {
                        Circle().fill(tag.color).frame(width: 10, height: 10)
                        DemoName(tag: tag)
                        Spacer()
                        Text("\(members.count)").foregroundStyle(.secondary)
                    }
                    .font(.subheadline.weight(.semibold))
                    .textCase(nil)
                    .foregroundStyle(.primary)
                }
            }
        }
        let untagged = list.filter { $0.tags.isEmpty }
        if !untagged.isEmpty && selectedTagIDs.isEmpty {
            Section("Без міток") {
                ForEach(untagged) { contact in row(contact) }
            }
        }
    }

    private func row(_ contact: Contact) -> some View {
        NavigationLink(value: contact) {
            ContactRow(contact: contact)
        }
        .matchedTransitionSource(id: contact.id, in: zoom)
        .swipeActions(edge: .trailing) {
            // Без role: .destructive, щоб рядок не зникав до підтвердження.
            Button("Видалити", systemImage: "trash") { pendingDelete = contact }
                .tint(.red)
        }
    }
}

struct ContactRow: View {
    let contact: Contact
    @Environment(\.dynamicTypeSize) private var typeSize

    private var subtitle: String {
        guard let days = contact.daysUntilDue() else {
            return FrequencyPreset.describe(days: contact.effectiveFrequencyDays)
        }
        if days < 0 { return L("Прострочено на %@", RelativeDay.span(-days)) }
        return L("Зв'язатися %@", RelativeDay.phrase(days))
    }

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(contact: contact, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                DemoName(contact: contact)
                    .font(.headline)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle((contact.daysUntilDue() ?? 1) < 0 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                TagStrip(tags: contact.sortedTags)
            }
        }
        .padding(.vertical, 2)
    }
}
