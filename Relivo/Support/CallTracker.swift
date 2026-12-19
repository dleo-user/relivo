import SwiftUI
import Observation

/// Ручний «підсумок дзвінка». iOS не показує стороннім застосункам дзвінки,
/// тож Relivo запам'ятовує дзвінок, розпочатий із застосунку, і після повернення
/// пропонує записати, як пройшла розмова.
@MainActor
@Observable
final class CallTracker {
    static let shared = CallTracker()

    struct PendingCall: Equatable {
        let contactID: UUID
        let startedAt: Date
    }

    /// Дзвінок, після якого ще не спитали про підсумок.
    private(set) var pending: PendingCall?
    /// Готовий до показу аркуш підсумку.
    var summary: PendingCall?

    private static let idKey = "pendingCall.contactID"
    private static let timeKey = "pendingCall.startedAt"
    private static let backgroundKey = "pendingCall.wentBackground"

    private init() {
        // Дзвінок міг тривати довго, і система встигла вивантажити застосунок.
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: Self.idKey), let id = UUID(uuidString: raw) {
            let time = defaults.double(forKey: Self.timeKey)
            pending = PendingCall(contactID: id, startedAt: Date(timeIntervalSince1970: time))
        }
    }

    /// Відкриває дзвінок і запам'ятовує, кому дзвонили.
    func call(_ contact: Contact, openURL: OpenURLAction) {
        guard let url = PhoneLinks.call(contact.phone) else { return }
        let call = PendingCall(contactID: contact.id, startedAt: .now)
        pending = call
        UserDefaults.standard.set(call.contactID.uuidString, forKey: Self.idKey)
        UserDefaults.standard.set(call.startedAt.timeIntervalSince1970, forKey: Self.timeKey)
        UserDefaults.standard.set(false, forKey: Self.backgroundKey)
        openURL(url)
    }

    /// Застосунок пішов у фон: розмова справді почалася (відкрився екран дзвінка).
    func movedToBackground() {
        guard pending != nil else { return }
        UserDefaults.standard.set(true, forKey: Self.backgroundKey)
    }

    /// Викликається, коли застосунок знову активний.
    func returnedToApp(now: Date = .now) {
        guard let call = pending else { return }
        let wentToCall = UserDefaults.standard.bool(forKey: Self.backgroundKey)
        let elapsed = now.timeIntervalSince(call.startedAt)
        // Без переходу у фон це було лише системне вікно «Подзвонити?», яке скасували.
        guard wentToCall else {
            if elapsed > 30 { clear() }
            return
        }
        clear()
        // Через добу підсумок уже не актуальний.
        if elapsed < 24 * 3600 { summary = call }
    }

    private func clear() {
        pending = nil
        UserDefaults.standard.removeObject(forKey: Self.idKey)
        UserDefaults.standard.removeObject(forKey: Self.timeKey)
        UserDefaults.standard.removeObject(forKey: Self.backgroundKey)
    }
}

extension CallTracker.PendingCall: Identifiable {
    var id: UUID { contactID }
}
