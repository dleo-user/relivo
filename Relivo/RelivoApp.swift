import SwiftUI
import SwiftData
import Combine

@main
struct RelivoApp: App {
    let container: ModelContainer

    /// Запуск з UI-тестів: чиста база в пам'яті й налаштування за замовчуванням.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")

    init() {
        if Self.isUITesting, let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        NotifyPrefs.registerDefaults()
        do {
            let schema = Schema(versionedSchema: RelivoSchemaV3.self)
            if Self.isUITesting {
                container = try ModelContainer(
                    for: schema,
                    migrationPlan: RelivoMigrationPlan.self,
                    configurations: ModelConfiguration(isStoredInMemoryOnly: true)
                )
            } else {
                container = try ModelContainer(for: schema, migrationPlan: RelivoMigrationPlan.self)
            }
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
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @State private var calls = CallTracker.shared

    var body: some View {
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
        .onAppear { appearance.apply() }
        .onChange(of: appearance) { _, value in value.apply() }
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
            if phase == .active {
                appearance.apply()
                calls.returnedToApp()
            }
            if phase == .background { calls.movedToBackground() }
            if phase == .active || phase == .background {
                NotificationScheduler.shared.scheduleRefresh(container: context.container, delay: .zero)
            }
        }
        .sheet(item: $calls.summary) { call in
            CallSummaryHost(call: call)
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            NotificationScheduler.shared.scheduleRefresh(container: context.container)
        }
    }
}


/// Шукає контакт за id і показує аркуш підсумку дзвінка.
private struct CallSummaryHost: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var matches: [Contact]
    let call: CallTracker.PendingCall

    init(call: CallTracker.PendingCall) {
        self.call = call
        let id = call.contactID
        _matches = Query(filter: #Predicate<Contact> { $0.id == id })
    }

    var body: some View {
        if let contact = matches.first {
            LogInteractionSheet(callSummaryFor: contact, startedAt: call.startedAt)
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }
}
