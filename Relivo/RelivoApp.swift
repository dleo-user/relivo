import SwiftUI
import SwiftData

@main
struct RelivoApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(
                for: Schema(versionedSchema: RelivoSchemaV1.self),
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
    }
}
