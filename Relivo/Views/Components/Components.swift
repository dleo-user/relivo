import SwiftUI
import UIKit

struct AvatarView: View {
    let contact: Contact
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let data = contact.photoData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                let pair = Self.colors(for: contact.displayName)
                ZStack {
                    LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text(contact.initials)
                        .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    /// Стабільний колір за ім'ям (String.hashValue змінюється між запусками).
    static func colors(for name: String) -> (Color, Color) {
        let sum = name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Brand.avatarPairs[sum % Brand.avatarPairs.count]
    }
}

struct TagChip: View {
    let name: String
    let color: Color
    var selected: Bool = false
    var compact: Bool = false

    var body: some View {
        Text(name)
            .font(compact ? .caption2.weight(.semibold) : .footnote.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, compact ? 7 : 10)
            .padding(.vertical, compact ? 3 : 6)
            .foregroundStyle(selected ? .white : color)
            .background(selected ? color : color.opacity(0.16), in: Capsule())
    }
}

extension TagChip {
    init(tag: ContactTag, selected: Bool = false, compact: Bool = false) {
        self.init(name: tag.displayName, color: tag.color, selected: selected, compact: compact)
    }
}

/// Перенос елементів на новий рядок, коли не вміщаються (мітки).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            width = max(width, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Рядок міток під іменем у списках.
struct TagStrip: View {
    let tags: [ContactTag]

    var body: some View {
        if !tags.isEmpty {
            HStack(spacing: 4) {
                ForEach(tags.prefix(3)) { tag in
                    TagChip(tag: tag, compact: true)
                }
                if tags.count > 3 {
                    Text("+\(tags.count - 3)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Кругла іконка з кольоровим фоном.
struct SymbolBadge: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.15), in: Circle())
    }
}

/// Дата народження: з роком — звичайний календар, без року — лише день і місяць.
struct BirthdayDateFields: View {
    @Binding var date: Date
    @Binding var yearKnown: Bool

    var body: some View {
        Toggle("Рік відомий", isOn: $yearKnown.animation())
        if yearKnown {
            DatePicker("Дата", selection: $date, displayedComponents: .date)
        } else {
            DayMonthPicker(date: $date)
        }
    }
}

/// Вибір дня й місяця без року. Дата зберігається у 2000 році (високосному),
/// щоб можна було вибрати 29 лютого.
struct DayMonthPicker: View {
    @Binding var date: Date

    private static let leapYear = 2000

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .ukrainian
        return calendar
    }

    private var components: DateComponents {
        Calendar.current.dateComponents([.month, .day], from: date)
    }

    private var daysInMonth: Int {
        let calendar = Self.calendar
        let first = calendar.date(from: DateComponents(year: Self.leapYear, month: components.month ?? 1, day: 1)) ?? date
        return calendar.range(of: .day, in: .month, for: first)?.count ?? 31
    }

    private var day: Binding<Int> {
        Binding { components.day ?? 1 } set: { set(day: $0, month: components.month ?? 1) }
    }

    private var month: Binding<Int> {
        Binding { components.month ?? 1 } set: { set(day: components.day ?? 1, month: $0) }
    }

    var body: some View {
        LabeledContent("Дата") {
            HStack(spacing: 4) {
                Picker("День", selection: day) {
                    ForEach(1...daysInMonth, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Місяць", selection: month) {
                    ForEach(Array(Self.calendar.monthSymbols.enumerated()), id: \.offset) { index, name in
                        Text(name).tag(index + 1)
                    }
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
    }

    private func set(day: Int, month: Int) {
        var calendar = Calendar.current
        calendar.timeZone = .current
        let first = calendar.date(from: DateComponents(year: Self.leapYear, month: month, day: 1)) ?? date
        let maxDay = calendar.range(of: .day, in: .month, for: first)?.count ?? 31
        date = calendar.date(from: DateComponents(year: Self.leapYear, month: month, day: min(day, maxDay))) ?? date
    }
}
