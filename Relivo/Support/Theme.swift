import SwiftUI
import UIKit

enum Brand {
    static let blue = Color(red: 0x00 / 255, green: 0x8E / 255, blue: 0xFE / 255)
    static let violet = Color(red: 0x8A / 255, green: 0x10 / 255, blue: 0xFD / 255)

    /// Кольори з логотипа, незмінні в обох темах (для градієнта).
    private static let royalLogo = Color(red: 0x09 / 255, green: 0x52 / 255, blue: 0xFC / 255)
    private static let indigoLogo = Color(red: 0x4C / 255, green: 0x1B / 255, blue: 0xF0 / 255)

    /// Для тексту й іконок: у темній темі трохи світліший, щоб читався на чорному.
    static let royal = adaptive(light: 0x0952FC, dark: 0x5A8DFF)
    /// Фірмовий індиго однаковий в обох темах, як і колір кнопок (AccentColor).
    static let indigo = indigoLogo

    static var gradient: LinearGradient {
        LinearGradient(colors: [blue, royalLogo, indigoLogo, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: 1
            )
        })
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
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            Color(.systemGroupedBackground)
            LinearGradient(
                colors: [Brand.blue.opacity(dark ? 0.22 : 0.16), Brand.violet.opacity(dark ? 0.16 : 0.10), .clear],
                startPoint: .topLeading,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
    }
}

/// Картка вмісту на екрані контакту. Біля країв екрана трохи зменшується
/// й притухає під час прокручування (крім режиму «Зменшення руху»).
struct CardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let still = reduceMotion
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
            .overlay {
                // У темній темі тонкий контур відділяє картку від фону.
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(.white.opacity(colorScheme == .dark ? 0.07 : 0), lineWidth: 1)
            }
            .scrollTransition(.animated(.smooth)) { effect, phase in
                effect
                    .opacity(still || phase.isIdentity ? 1 : 0.7)
                    .scaleEffect(still || phase.isIdentity ? 1 : 0.96)
            }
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

extension ContactTag {
    var color: Color { Color(hex: colorHex) ?? Brand.indigo }
}

/// Тактильний відгук для дій, після яких екран закривається
/// (`.sensoryFeedback` на такому екрані не встигає спрацювати).
@MainActor
enum Haptics {
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

/// Тема оформлення: як у системі, завжди світла або завжди темна.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: L("Як у системі")
        case .light: L("Світла")
        case .dark: L("Темна")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    /// Застосовує тему до вікон застосунку. Через вікно, а не `.preferredColorScheme`:
    /// інакше відкритий аркуш (Налаштування) не повертався до системної теми, доки його не закриєш.
    @MainActor
    func apply() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve) {
                    window.overrideUserInterfaceStyle = interfaceStyle
                }
            }
        }
    }
}
