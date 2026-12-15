import SwiftUI

/// Порожнє місце в дереві: «додати маму для Андрія».
struct EmptySlot: Identifiable, Hashable {
    let anchor: Contact
    let role: FamilyRole
    let gender: Gender
    let title: String

    var id: String { "e-\(anchor.id)-\(role.rawValue)-\(gender.rawValue)" }
}

struct TreeNode: Identifiable {
    enum Content {
        case center(Contact, label: String)
        /// `anchor` — людина, з якою цей родич пов'язаний безпосередньо.
        case person(Contact, label: String, anchor: Contact)
        case empty(EmptySlot)
    }

    let id: String
    let content: Content
    var position: CGPoint

    var isEmpty: Bool {
        if case .empty = content { return true }
        return false
    }
}

struct TreeLine: Identifiable {
    let id: Int
    var points: [CGPoint]
    let dashed: Bool
}

struct TreeLayout {
    var nodes: [TreeNode] = []
    var lines: [TreeLine] = []
    var size: CGSize = .zero
}

/// Розкладка родинного дерева: бабусі й дідусі → батьки → брати/сестри, друг, партнер → діти.
enum FamilyTreeLayout {
    static let nodeSize = CGSize(width: 100, height: 132)
    static let step: CGFloat = 116
    static let rowGap: CGFloat = 196
    static let padding: CGFloat = 48
    /// Відступ від верху вузла до центру аватарки.
    static let avatarCenterOffset: CGFloat = 36

    private struct Point {
        let at: CGPoint
        let dashed: Bool
    }

    static func build(focus: Contact, rootLabel: String, hideEmpty: Bool) -> TreeLayout {
        var layout = TreeLayout()
        var usedIDs = Set<String>()
        var lineCounter = 0

        func addNode(_ id: String, _ content: TreeNode.Content, at point: CGPoint) -> Bool {
            guard usedIDs.insert(id).inserted else { return false }
            layout.nodes.append(TreeNode(id: id, content: content, position: point))
            return true
        }

        func addLine(_ points: [CGPoint], dashed: Bool) {
            lineCounter += 1
            layout.lines.append(TreeLine(id: lineCounter, points: points, dashed: dashed))
        }

        func personID(_ contact: Contact) -> String { "c-\(contact.id)" }

        /// Лінії «батьки → діти» через спільну горизонтальну шину.
        func connect(parents: [Point], children: [Point]) {
            guard !children.isEmpty, !(parents.isEmpty && children.count < 2) else { return }
            let half = nodeSize.height / 2
            let childTop = children.map(\.at.y).min()! - half
            let busY: CGFloat
            if let parentY = parents.map(\.at.y).max() {
                busY = (parentY + half + childTop) / 2
            } else {
                busY = childTop - 22
            }
            let xs = parents.map(\.at.x) + children.map(\.at.x)
            let busDashed = (parents.isEmpty ? false : parents.allSatisfy(\.dashed)) || children.allSatisfy(\.dashed)
            if let minX = xs.min(), let maxX = xs.max(), maxX - minX > 0.5 {
                addLine([CGPoint(x: minX, y: busY), CGPoint(x: maxX, y: busY)], dashed: busDashed)
            }
            for parent in parents {
                addLine([CGPoint(x: parent.at.x, y: parent.at.y + half), CGPoint(x: parent.at.x, y: busY)], dashed: parent.dashed)
            }
            for child in children {
                addLine([CGPoint(x: child.at.x, y: busY), CGPoint(x: child.at.x, y: child.at.y - half)], dashed: child.dashed)
            }
        }

        /// Горизонтальна лінія між сусідніми вузлами ряду (партнери).
        func connectSideBySide(_ a: CGPoint, _ b: CGPoint, dashed: Bool) {
            let y = a.y - nodeSize.height / 2 + avatarCenterOffset
            let (left, right) = a.x < b.x ? (a, b) : (b, a)
            addLine([CGPoint(x: left.x + 40, y: y), CGPoint(x: right.x - 34, y: y)], dashed: dashed)
        }

        // Центр
        let center = CGPoint.zero
        _ = addNode(personID(focus), .center(focus, label: rootLabel), at: center)

        // Партнери праворуч
        var x = step
        var previous = center
        var currentPartnerPoint: CGPoint?
        let partners = focus.partnerRelations
        let current = partners.filter { $0.partnerStatus != .ex }
        let former = partners.filter { $0.partnerStatus == .ex }
        for relation in current {
            let p = CGPoint(x: x, y: 0)
            if addNode(personID(relation.other), .person(relation.other, label: relation.label, anchor: focus), at: p) {
                connectSideBySide(previous, p, dashed: false)
                if currentPartnerPoint == nil { currentPartnerPoint = p }
                previous = p
                x += step
            }
        }
        if current.isEmpty && !hideEmpty {
            let p = CGPoint(x: x, y: 0)
            let slot = EmptySlot(anchor: focus, role: .partner, gender: .unspecified, title: "Партнер")
            if addNode(slot.id, .empty(slot), at: p) {
                connectSideBySide(previous, p, dashed: true)
                previous = p
                x += step
            }
        }
        for relation in former {
            let p = CGPoint(x: x, y: 0)
            if addNode(personID(relation.other), .person(relation.other, label: relation.label, anchor: focus), at: p) {
                connectSideBySide(previous, p, dashed: true)
                previous = p
                x += step
            }
        }

        // Брати й сестри ліворуч
        var rowChildren: [Point] = [Point(at: center, dashed: false)]
        var sx = -step
        for sibling in focus.siblings {
            let p = CGPoint(x: sx, y: 0)
            let label = focus.relation(to: sibling)?.label
                ?? FamilyRole.sibling.label(for: sibling.gender, partnerStatus: nil)
            if addNode(personID(sibling), .person(sibling, label: label, anchor: focus), at: p) {
                rowChildren.append(Point(at: p, dashed: false))
                sx -= step
            }
        }
        if !hideEmpty {
            let p = CGPoint(x: sx, y: 0)
            let slot = EmptySlot(anchor: focus, role: .sibling, gender: .unspecified, title: "Брат / сестра")
            if addNode(slot.id, .empty(slot), at: p) {
                rowChildren.append(Point(at: p, dashed: true))
            }
        }

        func addGrandparents(of parent: Contact, at parentPoint: CGPoint) {
            let grandparents = parent.parents
            var entries: [(contact: Contact?, gender: Gender)] = grandparents.map { ($0, $0.gender) }
            if !hideEmpty && grandparents.count < 2 {
                let genders = Set(grandparents.map(\.gender))
                let missing: [Gender] = grandparents.isEmpty
                    ? [.female, .male]
                    : [genders.contains(.female) ? .male : .female]
                entries += missing.map { (nil, $0) }
            }
            var points: [Point] = []
            for (index, entry) in entries.enumerated() {
                let gx = parentPoint.x + (CGFloat(index) - CGFloat(entries.count - 1) / 2) * step
                let p = CGPoint(x: gx, y: -2 * rowGap)
                if let grandparent = entry.contact {
                    let label = FamilyRole.grandparentLabel(gender: grandparent.gender, side: parent.gender)
                    if addNode(personID(grandparent), .person(grandparent, label: label, anchor: parent), at: p) {
                        points.append(Point(at: p, dashed: false))
                    }
                } else {
                    let slot = EmptySlot(
                        anchor: parent, role: .parent, gender: entry.gender,
                        title: entry.gender == .female ? "Бабуся" : "Дідусь"
                    )
                    if addNode(slot.id, .empty(slot), at: p) {
                        points.append(Point(at: p, dashed: true))
                    }
                }
            }
            connect(parents: points, children: [Point(at: parentPoint, dashed: false)])
        }

        // Батьки, а над кожним — його батьки
        let parents = focus.parents
        var parentEntries: [(contact: Contact?, gender: Gender)] = parents.map { ($0, $0.gender) }
        if !hideEmpty && parents.count < 2 {
            let genders = Set(parents.map(\.gender))
            let missing: [Gender] = parents.isEmpty
                ? [.female, .male]
                : [genders.contains(.female) ? .male : .female]
            parentEntries += missing.map { (nil, $0) }
        }
        var parentPoints: [Point] = []
        let blockWidth = step * 2
        for (index, entry) in parentEntries.enumerated() {
            let px = (CGFloat(index) - CGFloat(parentEntries.count - 1) / 2) * blockWidth
            let p = CGPoint(x: px, y: -rowGap)
            if let parent = entry.contact {
                let label = FamilyRole.parent.label(for: parent.gender, partnerStatus: nil)
                guard addNode(personID(parent), .person(parent, label: label, anchor: focus), at: p) else { continue }
                parentPoints.append(Point(at: p, dashed: false))
                addGrandparents(of: parent, at: p)
            } else {
                let slot = EmptySlot(
                    anchor: focus, role: .parent, gender: entry.gender,
                    title: entry.gender == .female ? "Мама" : "Тато"
                )
                if addNode(slot.id, .empty(slot), at: p) {
                    parentPoints.append(Point(at: p, dashed: true))
                }
            }
        }
        connect(parents: parentPoints, children: rowChildren)

        // Діти під парою
        let kids = focus.children
        var kidEntries: [Contact?] = kids
        if !hideEmpty { kidEntries.append(nil) }
        let coupleX = currentPartnerPoint.map { $0.x / 2 } ?? 0
        var kidPoints: [Point] = []
        for (index, kid) in kidEntries.enumerated() {
            let kx = coupleX + (CGFloat(index) - CGFloat(kidEntries.count - 1) / 2) * step
            let p = CGPoint(x: kx, y: rowGap)
            if let kid {
                let label = focus.relation(to: kid)?.label ?? FamilyRole.child.label(for: kid.gender, partnerStatus: nil)
                if addNode(personID(kid), .person(kid, label: label, anchor: focus), at: p) {
                    kidPoints.append(Point(at: p, dashed: false))
                }
            } else {
                let slot = EmptySlot(anchor: focus, role: .child, gender: .unspecified, title: "Дитина")
                if addNode(slot.id, .empty(slot), at: p) {
                    kidPoints.append(Point(at: p, dashed: true))
                }
            }
        }
        var coupleParents = [Point(at: center, dashed: false)]
        if let currentPartnerPoint { coupleParents.append(Point(at: currentPartnerPoint, dashed: false)) }
        connect(parents: coupleParents, children: kidPoints)

        // Зсув у додатні координати
        let halfW = nodeSize.width / 2
        let halfH = nodeSize.height / 2
        let minX = (layout.nodes.map(\.position.x).min() ?? 0) - halfW - padding
        let maxX = (layout.nodes.map(\.position.x).max() ?? 0) + halfW + padding
        let minY = (layout.nodes.map(\.position.y).min() ?? 0) - halfH - padding
        let maxY = (layout.nodes.map(\.position.y).max() ?? 0) + halfH + padding
        for index in layout.nodes.indices {
            layout.nodes[index].position.x -= minX
            layout.nodes[index].position.y -= minY
        }
        for index in layout.lines.indices {
            layout.lines[index].points = layout.lines[index].points.map { CGPoint(x: $0.x - minX, y: $0.y - minY) }
        }
        layout.size = CGSize(width: maxX - minX, height: maxY - minY)
        return layout
    }
}
