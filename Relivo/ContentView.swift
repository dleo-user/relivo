import SwiftUI

struct ContentView: View {
    @State private var tapped = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0x00 / 255, green: 0x8E / 255, blue: 0xFE / 255),
                    Color(red: 0x09 / 255, green: 0x52 / 255, blue: 0xFC / 255),
                    Color(red: 0x4C / 255, green: 0x1B / 255, blue: 0xF0 / 255),
                    Color(red: 0x8A / 255, green: 0x10 / 255, blue: 0xFD / 255),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "hands.and.sparkles.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: tapped)

                Text("Relivo")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("Твої люди. Твої зв’язки.")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.9))

                Button {
                    tapped.toggle()
                } label: {
                    Text("Привіт!")
                        .font(.headline)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.glass)
                .sensoryFeedback(.success, trigger: tapped)
                .padding(.top, 12)
            }
            .padding()

            VStack {
                Spacer()
                Text("Версія \(version)")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.bottom, 8)
            }
        }
    }
}

#Preview {
    ContentView()
}
