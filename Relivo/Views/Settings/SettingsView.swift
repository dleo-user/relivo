import SwiftUI
import SwiftData
import UIKit
import UserNotifications
import UniformTypeIdentifiers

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
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system


    @Query(filter: #Predicate<Contact> { $0.isDemo == true }) private var demoContacts: [Contact]
    @Query(filter: #Predicate<ContactTag> { $0.isDemo == true }) private var demoTags: [ContactTag]

    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var testTick = 0
    @State private var confirmRemoveDemo = false
    @State private var demoTick = 0

    @State private var exportItem: ExportItem?
    @State private var showImporter = false
    @State private var pendingImport: Backup.File?
    @State private var backupMessage: BackupMessage?
    @State private var backupTick = 0
    @State private var widgetDiagnostics = ""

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
                    Picker("Тема", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .sensoryFeedback(.selection, trigger: appearance)
                } header: {
                    Text("Оформлення")
                }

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
                    Toggle("Демо-контакти", isOn: demoBinding)
                } header: {
                    Text("Демо-дані")
                } footer: {
                    Text(hasDemo
                         ? L("Вигадані люди й мітки з позначкою DEMO. Вимкніть, щоб прибрати їх разом з усім, що до них додано.")
                         : L("Вигадані люди й мітки, щоб подивитися, як працює Relivo. Ваші контакти не змінюються."))
                }

                Section {
                    Button("Експортувати копію", systemImage: "square.and.arrow.up") { exportBackup() }
                    Button("Відновити з файлу", systemImage: "square.and.arrow.down") { showImporter = true }
                } header: {
                    Text("Резервна копія")
                } footer: {
                    Text("Усі люди, історія, мітки, дати, родинні зв'язки й фото в одному файлі JSON. Збережіть його у «Файли» або надішліть собі, особливо перед перевстановленням Relivo.")
                }

                Section("Про застосунок") {
                    LabeledContent("Версія", value: appVersion)
                    DisclosureGroup("Перевірка віджета") {
                        Text(widgetDiagnostics)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Button("Оновити віджет", systemImage: "arrow.clockwise") {
                            WidgetSync.update(context: context)
                            widgetDiagnostics = SharedStore.diagnostics
                            Haptics.tap()
                        }
                    }
                }
            }
            .navigationTitle("Налаштування")
            .onAppear {
                WidgetSync.update(context: context)
                widgetDiagnostics = SharedStore.diagnostics
            }
            .onChange(of: appearance) { _, value in value.apply() }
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
                Text("Зникнуть усі записи з позначкою DEMO: люди, їхня історія, дати й мітки. Ваші контакти лишаться.")
            }
            .sensoryFeedback(.success, trigger: backupTick)
            .sheet(item: $exportItem) { item in
                ShareSheet(items: [item.url])
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                handlePicked(result)
            }
            .confirmationDialog(
                "Відновити з копії?",
                isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                titleVisibility: .visible,
                presenting: pendingImport
            ) { file in
                Button("Об'єднати з поточними") { runImport(file, mode: .merge) }
                Button("Замінити все", role: .destructive) { runImport(file, mode: .replace) }
                Button("Скасувати", role: .cancel) {}
            } message: { file in
                Text(importPrompt(for: file))
            }
            .alert(item: $backupMessage) { message in
                Alert(title: Text(message.title), message: Text(message.text), dismissButton: .default(Text("Гаразд")))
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

    // MARK: - Резервна копія

    private func exportBackup() {
        do {
            exportItem = ExportItem(url: try Backup.exportToTemporaryFile(from: context, appVersion: appVersion))
        } catch {
            backupMessage = BackupMessage(title: L("Не вдалося створити копію"), text: error.localizedDescription)
        }
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            do {
                pendingImport = try Backup.read(from: url)
            } catch {
                backupMessage = BackupMessage(title: L("Не вдалося відкрити файл"), text: error.localizedDescription)
            }
        case .failure(let error):
            backupMessage = BackupMessage(title: L("Не вдалося відкрити файл"), text: error.localizedDescription)
        }
    }

    private func importPrompt(for file: Backup.File) -> String {
        let date = file.exportedAt.formatted(date: .long, time: .shortened)
        return L("Копія від %@: %@.", date, Backup.summary(of: file).text) + "\n\n" + L("«Об'єднати» додасть записи, яких ще немає на телефоні. «Замінити все» спершу видалить усі поточні дані Relivo.")
    }

    private func runImport(_ file: Backup.File, mode: Backup.Mode) {
        pendingImport = nil
        do {
            let added = try withAnimation(.spring) { try Backup.apply(file, mode: mode, to: context) }
            backupTick += 1
            reschedule()
            backupMessage = BackupMessage(
                title: mode == .replace ? L("Дані відновлено") : L("Копію об'єднано"),
                text: added.contacts + added.interactions + added.tags + added.dates + added.familyLinks == 0
                    ? L("Усе з цього файлу вже є на телефоні.")
                    : L("Додано %@.", added.text)
            )
        } catch {
            context.rollback()
            backupMessage = BackupMessage(title: L("Не вдалося відновити"), text: error.localizedDescription)
        }
    }

    private func reschedule() {
        NotificationScheduler.shared.scheduleRefresh(container: context.container)
    }
}

private struct ExportItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct BackupMessage: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

/// Системне меню «Поділитися»: «Зберегти у Файли», AirDrop, месенджери.
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
