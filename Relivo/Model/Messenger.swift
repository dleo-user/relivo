import SwiftUI
import UIKit

/// Месенджер, через який можна написати людині.
enum Messenger: String, CaseIterable, Identifiable, Sendable {
    case telegram, whatsapp, viber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .telegram: "Telegram"
        case .whatsapp: "WhatsApp"
        case .viber: "Viber"
        }
    }

    /// Підказка в полі введення.
    var placeholder: String {
        switch self {
        case .telegram: L("@нік або номер")
        case .whatsapp, .viber: L("Номер телефону")
        }
    }

    /// Фірмовий колір месенджера.
    var color: Color {
        switch self {
        case .telegram: Color(red: 0x2A / 255, green: 0xAB / 255, blue: 0xEE / 255)
        case .whatsapp: Color(red: 0x25 / 255, green: 0xD3 / 255, blue: 0x66 / 255)
        case .viber: Color(red: 0x73 / 255, green: 0x60 / 255, blue: 0xF2 / 255)
        }
    }

    /// Знак усередині логотипа.
    var glyph: String {
        switch self {
        case .telegram: "paperplane.fill"
        case .whatsapp: "phone.fill"
        case .viber: "phone.fill"
        }
    }

    /// Посилання, що відкриває чат із людиною.
    func url(for handle: String) -> URL? {
        let value = handle.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return nil }
        switch self {
        case .telegram:
            let digits = PhoneLinks.digits(value)
            // Номер телефону: t.me/+380…, інакше нік.
            if digits.filter(\.isNumber).count >= 7, !value.contains(where: \.isLetter) {
                let number = digits.hasPrefix("+") ? digits : "+" + digits
                return URL(string: "https://t.me/\(number)")
            }
            return PhoneLinks.telegram(value)
        case .whatsapp:
            let digits = PhoneLinks.digits(value).filter(\.isNumber)
            return digits.isEmpty ? nil : URL(string: "https://wa.me/\(digits)")
        case .viber:
            let digits = PhoneLinks.digits(value).filter(\.isNumber)
            return digits.isEmpty ? nil : URL(string: "viber://chat?number=%2B\(digits)")
        }
    }
}

extension Contact {
    func handle(for messenger: Messenger) -> String {
        switch messenger {
        case .telegram: telegram
        case .whatsapp: whatsapp
        case .viber: viber
        }
    }

    func setHandle(_ value: String, for messenger: Messenger) {
        switch messenger {
        case .telegram: telegram = value
        case .whatsapp: whatsapp = value
        case .viber: viber = value
        }
    }

    /// Заповнені месенджери в порядку додавання; головний — першим.
    var messengers: [Messenger] {
        let ordered = Messenger.ordered(raw: messengerOrderRaw, filled: { !handle(for: $0).trimmingCharacters(in: .whitespaces).isEmpty })
        guard let primary = Messenger(rawValue: primaryMessengerRaw), ordered.contains(primary) else { return ordered }
        return [primary] + ordered.filter { $0 != primary }
    }

    /// Головний месенджер: обраний вручну або доданий першим.
    var primaryMessenger: Messenger? { messengers.first }

    func setPrimaryMessenger(_ messenger: Messenger) {
        primaryMessengerRaw = messenger.rawValue
    }
}

extension Messenger {
    /// Порядок із збереженого рядка плюс заповнені, яких у ньому ще немає.
    static func ordered(raw: String, filled: (Messenger) -> Bool) -> [Messenger] {
        var result: [Messenger] = []
        for part in raw.split(separator: ",") {
            if let m = Messenger(rawValue: String(part)), !result.contains(m), filled(m) { result.append(m) }
        }
        for m in allCases where filled(m) && !result.contains(m) { result.append(m) }
        return result
    }
}

/// Кругла емблема месенджера у фірмовому кольорі.
struct MessengerLogo: View {
    let messenger: Messenger
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            Circle().fill(messenger.color.gradient)
            switch messenger {
            case .telegram:
                Image(systemName: "paperplane.fill")
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(x: -size * 0.03, y: size * 0.02)
            case .whatsapp:
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: size * 0.6, weight: .regular))
                    .foregroundStyle(.white)
                    .overlay {
                        Image(systemName: "phone.fill")
                            .font(.system(size: size * 0.26, weight: .bold))
                            .foregroundStyle(messenger.color)
                            .offset(y: -size * 0.03)
                    }
            case .viber:
                Image(systemName: "message.fill")
                    .font(.system(size: size * 0.58, weight: .regular))
                    .foregroundStyle(.white)
                    .overlay {
                        Image(systemName: "phone.fill")
                            .font(.system(size: size * 0.24, weight: .bold))
                            .foregroundStyle(messenger.color)
                            .offset(y: -size * 0.03)
                    }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Кольорова картинка для меню: системні меню інакше перефарбовують іконки в один колір.
    @MainActor
    static func menuImage(_ messenger: Messenger) -> Image {
        let renderer = ImageRenderer(content: MessengerLogo(messenger: messenger, size: 26))
        renderer.scale = 3
        if let image = renderer.uiImage {
            return Image(uiImage: image.withRenderingMode(.alwaysOriginal))
        }
        return Image(systemName: messenger.glyph)
    }
}
