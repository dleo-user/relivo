import SwiftUI

enum Brand {
    static let blue = Color(red: 0x00 / 255, green: 0x8E / 255, blue: 0xFE / 255)
    static let royal = Color(red: 0x09 / 255, green: 0x52 / 255, blue: 0xFC / 255)
    static let indigo = Color(red: 0x4C / 255, green: 0x1B / 255, blue: 0xF0 / 255)
    static let violet = Color(red: 0x8A / 255, green: 0x10 / 255, blue: 0xFD / 255)

    static var gradient: LinearGradient {
        LinearGradient(colors: [blue, royal, indigo, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Пари кольорів для аватарок без фото.
    static let avatarPairs: [(Color, Color)] = [
        (blue, indigo),
        (indigo, violet),
        (Color(red: 1.0, green: 0.45, blue: 0.55), Color(red: 0.95, green: 0.25, blue: 0.6)),
        (Color(red: 1.0, green: 0.62, blue: 0.2), Color(red: 1.0, green: 0.38, blue: 0.3)),
        (Color(red: 0.2, green: 0.78, blue: 0.55), Color(red: 0.0, green: 0.6, blue: 0.7)),
        (Color(red: 0.35, green: 0.7, blue: 1.0), blue),
    ]
}

/// М'який фірмовий фон за списками й картками.
struct BrandBackground: View {
    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
            LinearGradient(
                colors: [Brand.blue.opacity(0.16), Brand.violet.opacity(0.10), .clear],
                startPoint: .topLeading,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
    }
}

/// Картка вмісту на екрані контакту.
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}

extension Color {
    init?(hex: String) {
        var string = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if string.hasPrefix("#") { string.removeFirst() }
        guard string.count == 6, let value = UInt32(string, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

extension RelivoSchemaV1.ContactTag {
    var color: Color { Color(hex: colorHex) ?? Brand.indigo }
}
