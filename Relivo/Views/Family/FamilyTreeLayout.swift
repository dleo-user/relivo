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
        /// Підпис групи («Інші родичі»).
        case caption(String)
    }

    let id: String
    let content: Content
    var position: CGPoint

    var isCaption: Bool {
        if case .caption = content { return true }
        return false
    }
}

/// Лінія між центрами аватарок. Малюється під вузлами.
struct TreeLine: Identifiable {
    enum Kind {
        /// Пара: партнери або батьки поруч.
        case straight
        /// Від пари вниз до дитини: плавна S-подібна крива.
        case descent
        /// Брати й сестри без батьків у дереві: дуга зверху.
        case arc
    }

    let id: Int
    let kind: Kind
    var from: CGPoint
    var to: CGPoint
    let dashed: Bool

    var path: Path {
        var path = Path()
        path.move(to: from)
        switch kind {
        case .straight:
            path.addLine(to: to)
        case .descent:
            let bend = (to.y - from.y) * 0.6
            path.addCurve(
                to: to,
                control1: CGPoint(x: from.x, y: from.y + bend),
                control2: CGPoint(x: to.x, y: to.y - bend)
            )
        case .arc:
            let lift: CGFloat = 70
            path.addCurve(
                to: to,
                control1: CGPoint(x: from.x, y: from.y - lift),
                control2: CGPoint(x: to.x, y: to.y - lift)
            )
        }
        return path
    }
}

struct TreeLayout {
    var nodes: [TreeNode] = []
    var lines: [TreeLine] = []
    var size: CGSize = .zero
    /// Де в дереві людина в центрі (для прокрутки до неї).
    var focusPoint: CGPoint = .zero
}

/// Розкладка родинного дерева: бабусі й дідусі → батьки → брати/сестри, людина, партнер → діти → інші родичі.
enum FamilyTreeLayout {
    static let nodeSize = CGSize(width: 104, height: 140)
    static let step: CGFloat = 120
    static let rowGap: CGFloat = 200
    static let padding: CGFloat = 56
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

        func avatar(_ p: CGPoint) -> CGPoint {
            CGPoint(x: p.x, y: p.y - nodeSize.height / 2 + avatarCenterOffset)
        }

        func addLine(_ kind: TreeLine.Kind, from: CGPoint, to: CGPoint, dashed: Bool) {
            lineCounter += 1
            layout.lines.append(TreeLine(id: lineCounter, kind: kind, from: from, to: to, dashed: dashed))
        }

        func personID(_ contact: Contact) -> String { "c-\(contact.id)" }

        /// Пара батьків з'єднується прямою, від її середини до кожної дитини йде крива.
        func descend(parents: [Point], children: [Point], coupleAlreadyDrawn: Bool = false) {
            guard !children.isEmpty else { return }
            let parentCenters = parents.map { avatar($0.at) }
            if parentCenters.isEmpty {
                // Без батьків: брати й сестри з'єднуються з першою дитиною дугою.
                guard let first = children.first else { return }
                for child in children.dropFirst() {
                    addLine(.arc, from: avatar(first.at), to: avatar(child.at), dashed: child.dashed)
                }
                return
            }
            let xs = parentCenters.map(\.x)
            let union = CGPoint(x: (xs.min()! + xs.max()!) / 2, y: parentCenters[0].y)
            if parentCenters.count > 1 && !coupleAlreadyDrawn {
                let sorted = parents.sorted { $0.at.x < $1.at.x }
                for (a, b) in zip(sorted, sorted.dropFirst()) {
                    addLine(.straight, from: avatar(a.at), to: avatar(b.at), dashed: a.dashed || b.dashed)
                }
            }
            let parentsDashed = parents.allSatisfy(\.dashed)
            for child in children {
                addLine(.descent, from: union, to: avatar(child.at), dashed: parentsDashed || child.dashed)
            }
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
                addLine(.straight, from: avatar(previous), to: avatar(p), dashed: false)
                if currentPartnerPoint == nil { currentPartnerPoint = p }
                previous = p
                x += step
            }
        }
        if current.isEmpty && !hideEmpty {
            let p = CGPoint(x: x, y: 0)
            let slot = EmptySlot(anchor: focus, role: .partner, gender: .unspecified, title: L("Партнер"))
            if addNode(slot.id, .empty(slot), at: p) {
                addLine(.straight, from: avatar(previous), to: avatar(p), dashed: true)
                previous = p
                x += step
            }
        }
        for relation in former {
            let p = CGPoint(x: x, y: 0)
            if addNode(personID(relation.other), .person(relation.other, label: relation.label, anchor: focus), at: p) {
                addLine(.straight, from: avatar(previous), to: avatar(p), dashed: true)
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
            let slot = EmptySlot(anchor: focus, role: .sibling, gender: .unspecified, title: L("Брат / сестра"))
            if addNode(slot.id, .empty(slot), at: p) {
                rowChildren.append(Point(at: p, dashed: true))
            }
        }

        func missingGenders(for existing: [Contact]) -> [Gender] {
            guard !hideEmpty, existing.count < 2 else { return [] }
            if existing.isEmpty { return [.female, .male] }
            return [existing.contains { $0.gender == .female } ? .male : .female]
        }

        func addGrandparents(of parent: Contact, at parentPoint: CGPoint) {
            let grandparents = parent.parents
            var entries: [(contact: Contact?, gender: Gender)] = grandparents.map { (contact: $0, gender: $0.gender) }
            entries += missingGenders(for: grandparents).map { (contact: nil, gender: $0) }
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
                        title: entry.gender == .female ? L("Бабуся") : L("Дідусь")
                    )
                    if addNode(slot.id, .empty(slot), at: p) {
                        points.append(Point(at: p, dashed: true))
                    }
                }
            }
            descend(parents: points, children: [Point(at: parentPoint, dashed: false)])
        }

        // Батьки, а над кожним — його батьки
        let parents = focus.parents
        var parentEntries: [(contact: Contact?, gender: Gender)] = parents.map { (contact: $0, gender: $0.gender) }
        parentEntries += missingGenders(for: parents).map { (contact: nil, gender: $0) }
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
                    title: entry.gender == .female ? L("Мама") : L("Тато")
                )
                if addNode(slot.id, .empty(slot), at: p) {
                    parentPoints.append(Point(at: p, dashed: true))
                }
            }
        }
        descend(parents: parentPoints, children: rowChildren)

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
                let slot = EmptySlot(anchor: focus, role: .child, gender: .unspecified, title: L("Дитина"))
                if addNode(slot.id, .empty(slot), at: p) {
                    kidPoints.append(Point(at: p, dashed: true))
                }
            }
        }
        var coupleParents = [Point(at: center, dashed: false)]
        if let currentPartnerPoint { coupleParents.append(Point(at: currentPartnerPoint, dashed: false)) }
        descend(parents: coupleParents, children: kidPoints, coupleAlreadyDrawn: true)

        // Інші родичі: тітки, дядьки, кузени, хрещені…
        let others = focus.relations(.other)
        var otherEntries: [FamilyRelation?] = others
        if !hideEmpty { otherEntries.append(nil) }
        if !otherEntries.isEmpty {
            let rowY = CGFloat(kidPoints.isEmpty ? 1 : 2) * rowGap
            _ = addNode("caption-others", .caption(L("Інші родичі")), at: CGPoint(x: 0, y: rowY - 80))
            for (index, relation) in otherEntries.enumerated() {
                let ox = (CGFloat(index) - CGFloat(otherEntries.count - 1) / 2) * step
                let p = CGPoint(x: ox, y: rowY + 20)
                if let relation {
                    _ = addNode(personID(relation.other), .person(relation.other, label: relation.label, anchor: focus), at: p)
                } else {
                    let slot = EmptySlot(anchor: focus, role: .other, gender: .unspecified, title: L("Інший родич"))
                    _ = addNode(slot.id, .empty(slot), at: p)
                }
            }
        }

        // Зсув у додатні координати
        let halfW = nodeSize.width / 2
        let halfH = nodeSize.height / 2
        let minX = (layout.nodes.map(\.position.x).min() ?? 0) - halfW - padding
        let maxX = (layout.nodes.map(\.position.x).max() ?? 0) + halfW + padding
        let minY = (layout.nodes.map(\.position.y).min() ?? 0) - halfH - padding
        let maxY = (layout.nodes.map(\.position.y).max() ?? 0) + halfH + padding
        func shift(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - minX, y: p.y - minY) }
        for index in layout.nodes.indices {
            layout.nodes[index].position = shift(layout.nodes[index].position)
        }
        for index in layout.lines.indices {
            layout.lines[index].from = shift(layout.lines[index].from)
            layout.lines[index].to = shift(layout.lines[index].to)
        }
        layout.size = CGSize(width: maxX - minX, height: maxY - minY)
        layout.focusPoint = shift(center)
        return layout
    }
}
