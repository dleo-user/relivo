import SwiftUI
import SwiftData
import UIKit
import UserNotifications

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(NotifyPrefs.enabledKey) private var enabled = true
    @AppStorage(NotifyPrefs.minutesKey) private var minutes = 600
    @AppStorage(NotifyPrefs.dueKey) private var due = true
    @AppStorage(NotifyPrefs.datesKey) private var dates = true
    @AppStorage(NotifyPrefs.daysBeforeKey) private var daysBefore = 1

    @AppStorage(WelcomePrefs.enabledKey) private var welcomeEnabled = true

    @Query(filter: #Predicate<Contact> { $0.isDemo == true }) private var demoContacts: [Contact]
    @Query(filter: #Predicate<ContactTag> { $0.isDemo == true }) private var demoTags: [ContactTag]

    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var testTick = 0
    @State private var confirmRemoveDemo = false
    @State private var demoTick = 0

    private var hasDemo: Bool { !demoContacts.isEmpty || !demoTags.isEmpty }

    /// Тумблер демо-даних: увімкнути — додати приклади, вимкнути — спершу підтвердження.
    private var demoBinding: Binding<Bool> {
        Binding {
            hasDemo
        } set: { isOn in
            if isOn {
                withAnimation(.spring) { SampleData.populate(in: context) }
                demoTick += 1
            } else {
                confirmRemoveDemo = true
            }
        }
    }

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes = (c.hour ?? 10) * 60 + (c.minute ?? 0)
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Сповіщення", isOn: $enabled.animation())
                    if enabled {
                        DatePicker("Час нагадувань", selection: time, displayedComponents: .hourAndMinute)
                        Toggle("Кому час написати", isOn: $due)
                        Toggle("Дні народження і події", isOn: $dates.animation())
                        if dates {
                            Picker("Нагадати заздалегідь", selection: $daysBefore) {
                                Text("Лише в день події").tag(0)
                                Text("За 1 день").tag(1)
                                Text("За 3 дні").tag(3)
                                Text("За тиждень").tag(7)
                            }
                        }
                    }
                } header: {
                    Text("Нагадування")
                } footer: {
                    Text("Щодня у вибраний час Relivo підкаже, кому варто написати сьогодні й завтра. Для окремої людини сповіщення вимикаються в її картці: «Змінити» → «Сповіщення».")
                }

                if enabled && status == .denied {
                    Section {
                        Label("Сповіщення для Relivo вимкнені в Параметрах iPhone", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Button("Відкрити Параметри") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }

                if enabled && status != .denied {
                    Section {
                        Button("Надіслати тестове сповіщення", systemImage: "bell.badge") {
                            Task {
                                if status == .notDetermined {
                                    await NotificationScheduler.shared.requestAuthorization()
                                    status = await NotificationScheduler.shared.authorizationStatus()
                                }
                                await NotificationScheduler.shared.sendTest()
                                testTick += 1
                            }
                        }
                    } footer: {
                        Text("Прийде за 3 секунди, навіть якщо Relivo відкритий.")
                    }
                }

                Section {
                    Toggle("Вітальний екран", isOn: $welcomeEnabled)
                } header: {
                    Text("Вигляд")
                } footer: {
                    Text("Під час запуску Relivo показує цитату про дружбу. Проведіть угору, щоб перейти до своїх зв'язків.")
                }

                Section {
                    Toggle("Демо-контакти", isOn: demoBinding)
                } header: {
                    Text("Демо-дані")
                } footer: {
                    Text(hasDemo
                         ? "Вигадані люди й мітки з позначкою \(SampleData.marker). Вимкніть, щоб прибрати їх разом з усім, що до них додано."
                         : "Вигадані люди й мітки, щоб подивитися, як працює Relivo. Ваші контакти не змінюються.")
                }

                Section("Про застосунок") {
                    LabeledContent("Версія", value: appVersion)
                }
            }
            .navigationTitle("Налаштування")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово", systemImage: "checkmark") { dismiss() }
                }
            }
            .sensoryFeedback(.success, trigger: testTick)
            .sensoryFeedback(.success, trigger: demoTick)
            .confirmationDialog("Прибрати демо-дані?", isPresented: $confirmRemoveDemo, titleVisibility: .visible) {
                Button("Прибрати демо-контакти", role: .destructive) {
                    withAnimation(.spring) { SampleData.remove(in: context) }
                    demoTick += 1
                }
                Button("Скасувати", role: .cancel) {}
            } message: {
                Text("Зникнуть усі записи з позначкою \(SampleData.marker): люди, їхня історія, дати й мітки. Ваші контакти лишаться.")
            }
            .task { await refreshStatus(requestIfNeeded: false) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refreshStatus(requestIfNeeded: false) } }
            }
            .onChange(of: enabled) { _, isOn in
                Task {
                    await refreshStatus(requestIfNeeded: isOn)
                    reschedule()
                }
            }
            .onChange(of: minutes) { reschedule() }
            .onChange(of: due) { reschedule() }
            .onChange(of: dates) { reschedule() }
            .onChange(of: daysBefore) { reschedule() }
        }
    }

    private func refreshStatus(requestIfNeeded: Bool) async {
        status = await NotificationScheduler.shared.authorizationStatus()
        if requestIfNeeded && status == .notDetermined {
            await NotificationScheduler.shared.requestAuthorization()
            status = await NotificationScheduler.shared.authorizationStatus()
        }
    }

    private func reschedule() {
        NotificationScheduler.shared.scheduleRefresh(container: context.container)
    }
}
