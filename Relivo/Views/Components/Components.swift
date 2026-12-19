import SwiftUI
import UIKit

struct AvatarView: View {
    let contact: Contact
    var size: CGFloat = 44
    /// Росте разом з розміром шрифту (Dynamic Type), але не більш ніж у півтора раза.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let side = size * min(scale, 1.5)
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
                        .font(.system(size: side * 0.38, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    /// Стабільний колір за ім'ям (String.hashValue змінюється між запусками).
    static func colors(for name: String) -> (Color, Color) {
        Brand.avatarPairs[colorIndex(for: name)]
    }

    static func colorIndex(for name: String) -> Int {
        let sum = name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return sum % Brand.avatarPairs.count
    }
}

/// Маленька позначка демо-запису. Окремий значок, а не текст у імені,
/// щоб її не можна було сплутати з прізвищем чи назвою.
struct DemoBadge: View {
    var compact: Bool = false
    @ScaledMetric(relativeTo: .caption2) private var regularSize: CGFloat = 9
    @ScaledMetric(relativeTo: .caption2) private var compactSize: CGFloat = 7.5

    var body: some View {
        Text("DEMO")
            .font(.system(size: compact ? compactSize : regularSize, weight: .heavy, design: .rounded))
            .tracking(0.6)
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 4 : 5)
            .padding(.vertical, compact ? 1.5 : 2)
            .background(
                LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing),
                in: Capsule()
            )
            .fixedSize()
            .accessibilityLabel("Демо")
    }
}

/// Ім'я з позначкою DEMO поруч, якщо запис демонстраційний.
struct DemoName: View {
    let name: String
    let isDemo: Bool
    var compact: Bool = false

    init(_ name: String, isDemo: Bool, compact: Bool = false) {
        self.name = name
        self.isDemo = isDemo
        self.compact = compact
    }

    init(contact: Contact, compact: Bool = false) {
        self.init(contact.plainName, isDemo: contact.isDemo, compact: compact)
    }

    init(tag: ContactTag, compact: Bool = false) {
        self.init(tag.name, isDemo: tag.isDemo, compact: compact)
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // На найбільших шрифтах значок іде під ім'я, щоб ім'я не стискалося до «Ма-ксим».
        let layout = typeSize.isAccessibilitySize && !compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 5))
        layout {
            Text(name)
            if isDemo { DemoBadge(compact: compact) }
        }
    }
}

struct TagChip: View {
    let name: String
    let color: Color
    var selected: Bool = false
    var compact: Bool = false
    var isDemo: Bool = false

    var body: some View {
        DemoName(name, isDemo: isDemo, compact: true)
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
        self.init(name: tag.name, color: tag.color, selected: selected, compact: compact, isDemo: tag.isDemo)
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
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let side = size * min(scale, 1.5)
        Image(systemName: symbol)
            .font(.system(size: side * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: side, height: side)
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
        calendar.locale = .app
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

    @State private var isPresented = false

    private var title: String {
        let formatter = DateFormatter()
        formatter.locale = .app
        formatter.setLocalizedDateFormatFromTemplate("dMMMM")
        return formatter.string(from: date)
    }

    /// Виглядає як системний компактний DatePicker (сіра плашка з датою),
    /// а по натисканню відкриває барабани дня й місяця — без року.
    var body: some View {
        LabeledContent("Дата") {
            Button {
                isPresented = true
            } label: {
                Text(title)
                    .foregroundStyle(isPresented ? Color.accentColor : Color.primary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .popover(isPresented: $isPresented) {
                HStack(spacing: 0) {
                    Picker("День", selection: day) {
                        ForEach(1...daysInMonth, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .frame(width: 70)
                    Picker("Місяць", selection: month) {
                        ForEach(Array(Self.calendar.monthSymbols.enumerated()), id: \.offset) { index, name in
                            Text(name).tag(index + 1)
                        }
                    }
                    .frame(width: 160)
                }
                .labelsHidden()
                .pickerStyle(.wheel)
                .padding(.horizontal, 12)
                .presentationCompactAdaptation(.popover)
                .sensoryFeedback(.selection, trigger: date)
            }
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
