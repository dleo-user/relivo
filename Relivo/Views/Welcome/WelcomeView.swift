import SwiftUI

enum WelcomePrefs {
    static let enabledKey = "welcome.enabled"

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }
}

/// Вітальний екран у стилі екрана блокування iPhone: цитата про дружбу,
/// а внизу смужка, яку треба провести вгору. Якщо користувач нічого не робить,
/// підказка час від часу підстрибує.
struct WelcomeView: View {
    let onUnlock: () -> Void

    @State private var quote = Quotes.random()
    @State private var now = Date()
    @State private var dragOffset: CGFloat = 0
    @State private var hintOffset: CGFloat = 0
    @State private var appeared = false
    @State private var unlockTick = 0
    @State private var unlocking = false

    /// Скільки треба протягнути вгору, щоб відкрити.
    private let threshold: CGFloat = 120

    var body: some View {
        GeometryReader { proxy in
            let progress = min(1, max(0, -dragOffset / max(proxy.size.height * 0.5, 1)))

            ZStack {
                Brand.gradient
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                        .padding(.top, 36)

                    Spacer(minLength: 24)

                    quoteCard
                        .padding(.horizontal, 28)

                    Spacer(minLength: 24)

                    hint
                        .offset(y: hintOffset)
                        .padding(.bottom, 10)
                }
                .opacity(1 - progress * 0.9)
                .scaleEffect(1 - progress * 0.06)
            }
            .offset(y: min(0, dragOffset) + max(0, dragOffset) * 0.15)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        guard !unlocking else { return }
                        dragOffset = value.translation.height
                    }
                    .onEnded { value in
                        guard !unlocking else { return }
                        let travelled = -value.translation.height
                        let flung = -value.predictedEndTranslation.height
                        if travelled > threshold || flung > threshold * 2.5 {
                            unlock(height: proxy.size.height)
                        } else {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { dragOffset = 0 }
                        }
                    }
            )
        }
        .foregroundStyle(.white)
        .statusBarHidden()
        .sensoryFeedback(.impact(weight: .light), trigger: unlockTick)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Відкрити Relivo") { onUnlock() }
        .onAppear {
            withAnimation(.smooth(duration: 0.8)) { appeared = true }
        }
        .task { await bounceHint() }
    }

    // MARK: - Pieces

    private var header: some View {
        VStack(spacing: 14) {
            Text(now.weekdayDayMonth.capitalizedFirst)
                .font(.headline)
                .opacity(0.85)
            Image("LogoGlyph")
                .resizable()
                .scaledToFit()
                .frame(width: 112)
                .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                .scaleEffect(appeared ? 1 : 0.85)
                .opacity(appeared ? 1 : 0)
            Text("Relivo")
                .font(.system(size: 44, weight: .bold, design: .rounded))
        }
    }

    private var quoteCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "quote.opening")
                .font(.title2)
                .opacity(0.7)
            Text(quote.text)
                .font(.system(.title3, design: .serif))
                .fixedSize(horizontal: false, vertical: true)
            Text("— \(quote.author)")
                .font(.subheadline.weight(.semibold))
                .opacity(0.8)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(22)
        .glassEffect(.regular.tint(.white.opacity(0.08)), in: .rect(cornerRadius: 28))
        .offset(y: appeared ? 0 : 20)
        .opacity(appeared ? 1 : 0)
        .accessibilityElement(children: .combine)
    }

    private var hint: some View {
        VStack(spacing: 12) {
            Text("Проведіть угору, щоб відкрити свої зв'язки")
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.center)
                .opacity(0.9)
            Capsule()
                .fill(.white)
                .frame(width: 134, height: 5)
        }
        .padding(.horizontal, 24)
        .onTapGesture { Task { await bounceOnce() } }
        .accessibilityHint("Проведіть угору або двічі торкніться, щоб відкрити")
    }

    // MARK: - Behaviour

    private func unlock(height: CGFloat) {
        unlocking = true
        unlockTick += 1
        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { dragOffset = -height }
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            onUnlock()
        }
    }

    /// Як на iPhone: перші секунди спокій, потім підказка підстрибує раз на кілька секунд.
    private func bounceHint() async {
        try? await Task.sleep(for: .seconds(3))
        while !Task.isCancelled {
            if dragOffset == 0 && !unlocking { await bounceOnce() }
            try? await Task.sleep(for: .seconds(2.4))
        }
    }

    private func bounceOnce() async {
        withAnimation(.easeOut(duration: 0.18)) { hintOffset = -16 }
        try? await Task.sleep(for: .milliseconds(180))
        withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { hintOffset = 0 }
        try? await Task.sleep(for: .milliseconds(450))
    }
}
