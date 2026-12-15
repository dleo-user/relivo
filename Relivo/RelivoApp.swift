import SwiftUI
import SwiftData
import Combine

@main
struct RelivoApp: App {
    let container: ModelContainer

    init() {
        NotifyPrefs.registerDefaults()
        do {
            container = try ModelContainer(
                for: Schema(versionedSchema: RelivoSchemaV2.self),
                migrationPlan: RelivoMigrationPlan.self
            )
        } catch {
            fatalError("Не вдалося відкрити базу даних: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var showWelcome = WelcomePrefs.enabled

    var body: some View {
        ZStack {
            tabs
            if showWelcome {
                WelcomeView {
                    withAnimation(.smooth(duration: 0.3)) { showWelcome = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
    }

    private var tabs: some View {
        TabView {
            Tab("Сьогодні", systemImage: "sun.max.fill") {
                HomeView()
            }
            Tab("Контакти", systemImage: "person.2.fill") {
                ContactsListView()
            }
            Tab("Мітки", systemImage: "tag.fill") {
                TagManagerView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .task {
            SampleData.markLegacyDemo(in: context)
            let scheduler = NotificationScheduler.shared
            scheduler.configure()
            if NotifyPrefs.current.enabled {
                await scheduler.requestAuthorization()
            }
            scheduler.scheduleRefresh(container: context.container, delay: .zero)
        }
        .onChange(of: scenePhase) { _, phase in
            // Після повернення в застосунок і перед виходом перераховуємо сповіщення.
            if phase == .active || phase == .background {
                NotificationScheduler.shared.scheduleRefresh(container: context.container, delay: .zero)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            NotificationScheduler.shared.scheduleRefresh(container: context.container)
        }
    }
}
