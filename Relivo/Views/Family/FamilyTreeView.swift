import SwiftUI
import SwiftData

/// Маршрут навігації до дерева конкретної людини.
struct FamilyTreeRoute: Hashable {
    let contact: Contact
}

private struct RemovalRequest: Identifiable {
    let id = UUID()
    let person: Contact
    let anchor: Contact
}

struct FamilyTreeView: View {
    @Environment(\.modelContext) private var context

    let root: Contact

    @AppStorage("familyTree.hideEmpty") private var hideEmpty = false
    @State private var focus: Contact
    @State private var scale: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @State private var addingSlot: EmptySlot?
    @State private var editingRecord: Contact?
    @State private var openedContact: Contact?
    @State private var removal: RemovalRequest?
    @State private var hapticTick = 0

    private static let zoomRange: ClosedRange<CGFloat> = 0.4...2.0

    init(root: Contact) {
        self.root = root
        _focus = State(initialValue: root)
    }

    private var focusLabel: String {
        if focus.id == root.id { return focus.isFullContact ? "У центрі" : "Запис" }
        return root.relation(to: focus).map { "\($0.label) · \(root.firstName.isEmpty ? root.displayName : root.firstName)" } ?? ""
    }

    var body: some View {
        let layout = FamilyTreeLayout.build(focus: focus, rootLabel: focusLabel, hideEmpty: hideEmpty)
        let zoom = min(max(scale * pinch, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)

        ScrollView([.horizontal, .vertical]) {
            treeCanvas(layout)
                .scaleEffect(zoom, anchor: .topLeading)
                .frame(width: layout.size.width * zoom, height: layout.size.height * zoom, alignment: .topLeading)
        }
        .defaultScrollAnchor(.center)
        .scrollIndicators(.hidden)
        .simultaneousGesture(
            MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { value in
                    scale = min(max(scale * value.magnification, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
                }
        )
        .background(BrandBackground())
        .navigationTitle("Родинне дерево")
        .navigationSubtitle(focus.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Вигляд", systemImage: "slider.horizontal.3") {
                    Toggle("Ховати порожні гілки", systemImage: "eye.slash", isOn: $hideEmpty.animation(.spring(duration: 0.4)))
                    Button("Звичайний масштаб", systemImage: "arrow.up.left.and.down.right.magnifyingglass") {
                        withAnimation(.spring(duration: 0.4)) { scale = 1 }
                    }
                    if focus.id != root.id {
                        Button("Повернутися до \(root.displayName)", systemImage: "arrow.uturn.backward") {
                            recenter(on: root)
                        }
                    }
                }
            }
        }
        .sheet(item: $addingSlot) { slot in
            AddRelativeSheet(slot: slot)
        }
        .sheet(item: $editingRecord) { record in
            NavigationStack {
                RelativeFormView(existing: record)
            }
        }
        .navigationDestination(item: $openedContact) { contact in
            ContactDetailView(contact: contact)
        }
        .confirmationDialog(
            "Прибрати з дерева?",
            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
            titleVisibility: .visible,
            presenting: removal
        ) { request in
            Button("Прибрати", role: .destructive) {
                withAnimation(.spring(duration: 0.4)) {
                    FamilyActions.disconnect(request.person, request.anchor, in: context)
                }
                hapticTick += 1
            }
        } message: { request in
            Text(request.person.isFullContact
                 ? "Зв'язок буде видалено, а сам контакт залишиться."
                 : "Запис «\(request.person.displayName)» буде видалено, якщо він більше ні з ким не пов'язаний.")
        }
        .sensoryFeedback(.selection, trigger: focus.id)
        .sensoryFeedback(.success, trigger: hapticTick)
    }

    // MARK: - Canvas

    private func treeCanvas(_ layout: TreeLayout) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                for line in layout.lines {
                    var path = Path()
                    path.addLines(line.points)
                    ctx.stroke(
                        path,
                        with: .color(Brand.indigo.opacity(line.dashed ? 0.28 : 0.45)),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: line.dashed ? [5, 6] : [])
                    )
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)

            ForEach(layout.nodes) { node in
                nodeView(node)
                    .frame(width: FamilyTreeLayout.nodeSize.width, height: FamilyTreeLayout.nodeSize.height, alignment: .top)
                    .position(node.position)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .animation(.spring(duration: 0.45), value: layout.nodes.map(\.id))
    }

    @ViewBuilder
    private func nodeView(_ node: TreeNode) -> some View {
        switch node.content {
        case .center(let contact, let label):
            Menu {
                personMenu(contact, anchor: nil)
            } label: {
                TreePersonNode(contact: contact, label: label, isCenter: true)
            }
            .buttonStyle(.plain)
        case .person(let contact, let label, let anchor):
            Menu {
                personMenu(contact, anchor: anchor)
            } label: {
                TreePersonNode(contact: contact, label: label, isCenter: false)
            }
            .buttonStyle(.plain)
        case .empty(let slot):
            Button {
                addingSlot = slot
            } label: {
                TreeEmptyNode(title: slot.title)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func personMenu(_ contact: Contact, anchor: Contact?) -> some View {
        if contact.isFullContact {
            Button("Відкрити картку", systemImage: "person.crop.circle") { openedContact = contact }
        } else {
            Button("Змінити запис", systemImage: "pencil") { editingRecord = contact }
            Button("Зробити повним контактом", systemImage: "person.crop.circle.badge.plus") {
                withAnimation { contact.isFullContact = true }
                try? context.save()
                hapticTick += 1
            }
        }
        if contact.id != focus.id {
            Button("Дерево: \(contact.displayName)", systemImage: "arrow.triangle.branch") {
                recenter(on: contact)
            }
        }
        if let anchor, !contact.links(with: anchor).isEmpty {
            Divider()
            Button("Прибрати з дерева", systemImage: "minus.circle", role: .destructive) {
                removal = RemovalRequest(person: contact, anchor: anchor)
            }
        }
    }

    private func recenter(on contact: Contact) {
        withAnimation(.spring(duration: 0.5)) { focus = contact }
    }
}

// MARK: - Вузли

struct TreePersonNode: View {
    let contact: Contact
    let label: String
    let isCenter: Bool

    var body: some View {
        VStack(spacing: 6) {
            AvatarView(contact: contact, size: isCenter ? 72 : 60)
                .overlay {
                    if isCenter {
                        Circle()
                            .strokeBorder(Brand.gradient, lineWidth: 3)
                            .padding(-5)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !contact.isFullContact {
                        Image(systemName: "note.text")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color.gray, in: Circle())
                            .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 2))
                            .accessibilityHidden(true)
                    }
                }
                .shadow(color: Brand.indigo.opacity(isCenter ? 0.3 : 0.12), radius: isCenter ? 12 : 6, y: 4)
                .padding(.top, isCenter ? 0 : 6)
            Text(contact.displayName)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            if !label.isEmpty {
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label.isEmpty ? contact.displayName : "\(contact.displayName), \(label)")
    }
}

struct TreeEmptyNode: View {
    let title: String

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                Circle()
                    .strokeBorder(Brand.indigo.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Brand.indigo)
            }
            .frame(width: 60, height: 60)
            .padding(.top, 6)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Додати: \(title)")
        .accessibilityAddTraits(.isButton)
    }
}
