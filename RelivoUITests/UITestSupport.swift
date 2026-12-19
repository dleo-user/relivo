import XCTest

/// Спільні помічники UI-тестів: запуск, переклад, пошук елементів, скріншоти й журнал.
///
/// Тести діють як користувач: торкаються кнопок за їхніми підписами.
/// Підписи в коді українські (це ключі перекладу), а `t()` перекладає їх
/// англійською з `Relivo/en.lproj/Localizable.strings`, коли тест іде англійською.
class RelivoUITestCase: XCTestCase {
    static let env = ProcessInfo.processInfo.environment
    /// Мова інтерфейсу: uk або en.
    static let lang = env["RELIVO_LANG"] ?? "uk"
    /// Тема: light або dark.
    static let appearance = env["RELIVO_APPEARANCE"] ?? "light"
    /// Папка для скріншотів і журналу (на Mac-машині збірки).
    static let outDir: URL? = env["RELIVO_SCREENSHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    static var config: String { "\(lang)-\(appearance)" }

    /// Переклади: ключ (українською) → англійською.
    static let english: [String: String] = {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Relivo/en.lproj/Localizable.strings")
        return (NSDictionary(contentsOf: source) as? [String: String]) ?? [:]
    }()

    var app: XCUIApplication!
    private var shotIndex = 0

    /// Коротка назва тесту для імен файлів, напр. "testAddContact".
    var testName: String {
        let raw = name.split(separator: " ").last.map(String.init) ?? name
        return raw.trimmingCharacters(in: CharacterSet(charactersIn: "[]-"))
    }

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    // MARK: - Запуск

    @MainActor
    func launch(extraArguments: [String] = [], appearance: String? = RelivoUITestCase.appearance) {
        app = XCUIApplication()
        var args = [
            "-uiTesting",
            "-AppleLanguages", "(\(Self.lang))",
            "-AppleLocale", Self.lang == "en" ? "en_US" : "uk_UA",
        ]
        if let appearance { args += ["-appearance", appearance] }
        app.launchArguments = args + extraArguments
        app.launch()
        log("— \(testName): запуск (\(Self.config)) \(extraArguments.joined(separator: " "))")
        dismissSystemAlerts()
        _ = app.tabBars.firstMatch.waitForExistence(timeout: 10)
    }

    /// Закриває системні запити (дозвіл на сповіщення тощо), якщо з'явилися.
    @MainActor
    func dismissSystemAlerts(timeout: TimeInterval = 4) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: timeout) else { return }
        snap("system-alert")
        for label in ["Allow", "Дозволити", "OK", "Гаразд"] {
            let button = alert.buttons[label]
            if button.exists { button.tap(); log("системний запит: натиснуто «\(label)»"); return }
        }
        alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
    }

    // MARK: - Переклад

    func t(_ key: String) -> String {
        guard Self.lang == "en" else { return key }
        return Self.english[key] ?? key
    }

    /// Частина перекладеного шаблону до `%@`, напр. «Додати: ».
    func prefix(_ key: String) -> String {
        let text = t(key)
        guard let range = text.range(of: "%@") else { return text }
        return String(text[..<range.lowerBound])
    }

    // MARK: - Пошук

    @MainActor
    func button(_ key: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", t(key))).firstMatch
    }

    @MainActor
    func el(_ key: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", t(key))).firstMatch
    }

    @MainActor
    func anyContaining(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    func cell(containing text: String) -> XCUIElement {
        app.cells.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    // MARK: - Дії

    /// Чекає елемент; якщо його немає, записує збій зі скріншотом і деревом елементів.
    @MainActor
    @discardableResult
    func expect(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 6) -> Bool {
        if element.waitForExistence(timeout: timeout) {
            log("  ok  \(what)")
            return true
        }
        fail("не знайдено: \(what)")
        return false
    }

    @MainActor
    func fail(_ message: String) {
        log("  FAIL \(message)")
        snap("FAIL-\(message.prefix(40))")
        dumpTree(message)
        XCTFail("[\(Self.config)] \(message)")
    }

    /// Торкається кнопки (або будь-якого елемента) з підписом `key`.
    @MainActor
    @discardableResult
    func tap(_ key: String, timeout: TimeInterval = 6) -> Bool {
        let b = button(key)
        if b.waitForExistence(timeout: timeout) {
            scrollIntoView(b)
            b.tap()
            log("  tap «\(t(key))»")
            return true
        }
        let a = el(key)
        if a.exists {
            scrollIntoView(a)
            a.tap()
            log("  tap «\(t(key))» (не кнопка)")
            return true
        }
        fail("немає кнопки «\(t(key))»")
        return false
    }

    /// Кнопка на панелі навігації (щоб не сплутати з такою ж кнопкою в списку).
    @MainActor
    @discardableResult
    func tapNav(_ key: String) -> Bool {
        let b = app.navigationBars.buttons.matching(NSPredicate(format: "label == %@", t(key))).firstMatch
        if b.waitForExistence(timeout: 5) { b.tap(); log("  tap на панелі «\(t(key))»"); return true }
        return tap(key)
    }

    @MainActor
    @discardableResult
    func tapTab(_ key: String) -> Bool {
        let tab = app.tabBars.buttons[t(key)]
        if tab.waitForExistence(timeout: 3) && tab.isHittable { tab.tap(); log("  вкладка «\(t(key))»"); return true }
        // Після прокрутки панель вкладок згортається до однієї кнопки: розгортаємо її.
        for _ in 0..<3 {
            let bar = app.tabBars.firstMatch
            if bar.exists { bar.buttons.element(boundBy: 0).tap() }
            if tab.waitForExistence(timeout: 2) && tab.isHittable { tab.tap(); log("  вкладка «\(t(key))» (після розгортання)"); return true }
            let list: XCUIElement = app.collectionViews.firstMatch
            if list.exists { list.swipeDown(velocity: .fast) }
            if tab.waitForExistence(timeout: 2) && tab.isHittable { tab.tap(); log("  вкладка «\(t(key))» (після прокрутки)"); return true }
        }
        return tap(key)
    }

    /// Гортає форму, поки елемент не вийде з-під клавіатури.
    @MainActor
    func liftAboveKeyboard(_ element: XCUIElement) {
        for _ in 0..<5 {
            let keyboard = app.keyboards.firstMatch
            guard keyboard.exists, element.exists, element.frame.maxY > keyboard.frame.minY - 8 else { return }
            app.collectionViews.firstMatch.swipeUp(velocity: .slow)
        }
    }

    /// Гортає картку контакту (ScrollView). Не тягне весь екран донизу:
    /// на картці, відкритій «зумом», такий жест закриває її.
    @MainActor
    func scrollCard(up: Bool = true) {
        let scroll: XCUIElement = app.scrollViews.firstMatch
        let target: XCUIElement = scroll.exists ? scroll : app
        if up { target.swipeUp(velocity: .slow) } else { target.swipeDown(velocity: .slow) }
    }

    /// Гортає список, поки елемент не стане доступним для натискання.
    @MainActor
    func scrollIntoView(_ element: XCUIElement, maxSwipes: Int = 8) {
        var swipes = 0
        while (!element.exists || !element.isHittable) && swipes < maxSwipes {
            let root: XCUIElement = app
            let scrollable: XCUIElement = root.collectionViews.firstMatch.exists ? root.collectionViews.firstMatch
                : (root.scrollViews.firstMatch.exists ? root.scrollViews.firstMatch : root)
            scrollable.swipeUp(velocity: .slow)
            swipes += 1
        }
    }

    /// Шукає елемент, гортаючи донизу.
    @MainActor
    @discardableResult
    func scrollToFind(_ element: XCUIElement, _ what: String, maxSwipes: Int = 10) -> Bool {
        if element.exists && element.isHittable { return true }
        scrollIntoView(element, maxSwipes: maxSwipes)
        return expect(element, what, timeout: 2)
    }

    @MainActor
    func typeInto(_ field: XCUIElement, _ text: String, what: String) {
        if !field.waitForExistence(timeout: 2) { scrollIntoView(field) }
        guard expect(field, what) else { return }
        scrollIntoView(field)
        field.tap()
        field.typeText(text)
        log("  ввід у «\(what)»: \(text)")
    }

    /// Перемикає тумблер з підписом `key`; перевіряє, що значення змінилося.
    @MainActor
    @discardableResult
    func toggle(_ key: String, expectChange: Bool = true) -> Bool {
        let sw = app.switches.matching(NSPredicate(format: "label == %@", t(key))).firstMatch
        guard sw.waitForExistence(timeout: 5) else {
            fail("немає тумблера «\(t(key))»")
            return false
        }
        scrollIntoView(sw)
        liftAboveKeyboard(sw)
        let before = sw.value as? String
        let inner = sw.switches.firstMatch
        if inner.exists && inner.isHittable { inner.tap() } else { sw.tap() }
        if !expectChange {
            // Напр. вимкнення демо спершу питає підтвердження, значення ще не змінюється.
            log("  тумблер «\(t(key))» натиснуто")
            return true
        }
        if (sw.value as? String) == before {
            // Подекуди торкання підпису не перемикає: тиснемо на сам перемикач праворуч.
            sw.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        let after = sw.value as? String
        if after == before {
            fail("тумблер «\(t(key))» не перемкнувся (\(before ?? "?"))")
            return false
        }
        log("  тумблер «\(t(key))»: \(before ?? "?") → \(after ?? "?")")
        return true
    }

    /// Закриває меню чи спливне вікно торканням угорі екрана.
    @MainActor
    func tapOutside() {
        let dismiss = app.descendants(matching: .any)["PopoverDismissRegion"]
        if dismiss.exists {
            dismiss.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        }
        // Якщо меню ще відкрите, торкаємося порожнього місця збоку.
        if dismiss.waitForExistence(timeout: 0.5) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap()
        }
    }

    @MainActor
    func goBack() {
        let system = app.navigationBars.buttons["BackButton"]
        if system.exists {
            let screen = app.navigationBars.firstMatch.identifier
            system.tap()
            // Перше торкання могло лише закрити відкрите меню: тоді тиснемо ще раз.
            sleep(1)
            if system.exists && app.navigationBars[screen].exists {
                system.tap()
                sleep(1)
            }
            log("  назад")
            return
        }
        // Інакше «назад» — найлівіша кнопка панелі навігації.
        let buttons = app.navigationBars.buttons.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
        if let back = buttons.min(by: { $0.frame.minX < $1.frame.minX }), back.frame.minX < 80 {
            back.tap()
            log("  назад")
        } else {
            log("  назад: кнопку не знайдено")
        }
    }

    // MARK: - Скріншоти й журнал

    /// Ім'я файлу без символів, які не приймають артефакти GitHub і Windows.
    static func safeFileName(_ text: String) -> String {
        // Латиницею й без розділових знаків: короткі імена, які приймають усі системи.
        let latin = text.applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? text
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let mapped = latin.unicodeScalars.map { scalar -> Character in
            scalar.isASCII && allowed.contains(scalar) ? Character(scalar) : "-"
        }
        return String(String(mapped).prefix(60))
    }

    @MainActor
    func snap(_ title: String) {
        shotIndex += 1
        let screenshot = XCUIScreen.main.screenshot()
        let safe = Self.safeFileName(title)
        let fileName = String(format: "%@-%02d-%@", testName, shotIndex, safe)
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(Self.config)/\(fileName)"
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let dir = Self.outDir?.appendingPathComponent(Self.config, isDirectory: true) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: dir.appendingPathComponent(fileName + ".png"))
    }

    func log(_ line: String) {
        print("[RELIVO] \(line)")
        guard let dir = Self.outDir?.appendingPathComponent(Self.config, isDirectory: true) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("log.txt")
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: file)
        }
    }

    /// Дерево елементів екрана: допомагає зрозуміти, чому щось не знайшлося.
    private var treeDumps = 0

    @MainActor
    func dumpTree(_ reason: String) {
        // Дерево знімається довго: досить перших кількох на тест.
        treeDumps += 1
        guard treeDumps <= 4 else { return }
        guard let dir = Self.outDir?.appendingPathComponent(Self.config, isDirectory: true) else { return }
        let safe = Self.safeFileName(String(reason.prefix(40)))
        let file = dir.appendingPathComponent("\(testName)-tree-\(safe).txt")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? app.debugDescription.data(using: .utf8)?.write(to: file)
    }
}
