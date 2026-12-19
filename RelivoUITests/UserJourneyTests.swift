import XCTest

/// Сценарії «як користувач»: кожен тест запускає застосунок з чистою базою,
/// проходить шлях і знімає скріншоти на кожному кроці.
final class UserJourneyTests: RelivoUITestCase {

    // MARK: - 1. Перший запуск і порожні екрани

    @MainActor
    func test01EmptyStates() {
        launch()
        snap("today-empty")
        expect(el("Почнімо з ваших людей"), "привітання на порожньому «Сьогодні»")

        tapTab("Контакти")
        snap("contacts-empty")
        expect(el("Почнімо з ваших людей"), "привітання на порожніх «Контактах»")

        tapTab("Мітки")
        snap("tags-empty")
        expect(el("Ще немає міток"), "порожній стан міток")

        tapTab("Сьогодні")
        tap("Налаштування")
        snap("settings-top")
        scrollIntoView(el("Версія"))
        snap("settings-bottom")
        tap("Готово")
    }

    // MARK: - 2. Новий контакт від початку до кінця

    @MainActor
    func test02AddContactFullJourney() {
        launch()
        tapTab("Контакти")
        tapNav("Додати контакт")
        snap("add-menu")
        tap("Новий контакт")
        expect(el("Новий контакт"), "форма нового контакту")
        snap("editor-empty")

        let done = button("Готово")
        if done.exists && done.isEnabled { fail("«Готово» активна, хоча ім'я порожнє") }

        typeInto(app.textFields[t("Ім'я")], "Olena", what: "Ім'я")
        typeInto(app.textFields[t("Прізвище")], "Petrenko", what: "Прізвище")
        snap("editor-name")

        // Частота
        tap("Як часто спілкуватися")
        snap("frequency-menu")
        tap("Щомісяця")

        // Нова мітка через «+ Нова»
        tap("Нова мітка")
        let alertField = app.alerts.textFields.firstMatch
        if expect(alertField, "поле назви мітки в діалозі") {
            alertField.typeText("Gym")
            snap("new-tag-alert")
            tap("Додати")
        }

        // Телефон
        typeInto(app.textFields[t("Телефон")], "+380671234567", what: "Телефон")

        // Месенджер Telegram
        if scrollToFind(button("Додати месенджер"), "кнопка «Додати месенджер»") {
            liftAboveKeyboard(button("Додати месенджер"))
            button("Додати месенджер").tap()
            if !el("Telegram").waitForExistence(timeout: 3) {
                liftAboveKeyboard(button("Додати месенджер"))
                button("Додати месенджер").tap()
            }
            snap("messenger-menu")
            tap("Telegram")
            let tg = app.textFields[t("@нік або номер")]
            typeInto(tg, "olena_p", what: "Telegram")
        }
        snap("editor-contacts-filled")

        // День народження без року
        if toggle("День народження") {
            snap("birthday-on")
            toggle("Рік відомий")
            snap("birthday-no-year")
        }

        // Ми вже спілкувалися
        if scrollToFind(app.switches[t("Ми вже спілкувалися")], "тумблер «Ми вже спілкувалися»") {
            toggle("Ми вже спілкувалися")
            snap("last-contact")
        }

        tap("Готово")
        expect(cell(containing: "Olena"), "Olena в списку контактів")
        snap("contacts-with-olena")

        // Картка
        cell(containing: "Olena").tap()
        expect(button("Зв'язався"), "кнопка «Зв'язався» на картці")
        snap("card-top")
        expect(button("Дзвінок"), "кнопка «Дзвінок» (є телефон)")
        expect(anyContaining("Gym"), "мітка Gym на картці")

        // «Зв'язався» → швидкий запис
        tap("Зв'язався")
        expect(el("Як ви зв'язалися?"), "аркуш «Як ви зв'язалися?»")
        snap("checkin-sheet")
        tap("Повідомлення")
        snap("checkin-message-channels")
        // Поле нотатки нижче видимої частини аркуша: гортаємо (аркуш розгортається).
        let noteQuery = NSPredicate(format: "placeholderValue == %@ OR label == %@", t("Про що говорили?"), t("Про що говорили?"))
        let note = app.descendants(matching: .any).matching(noteQuery).firstMatch
        if !note.exists { app.collectionViews.firstMatch.swipeUp(velocity: .slow) }
        snap("checkin-scrolled")
        typeInto(note, "Talked about the trip", what: "нотатка розмови")
        tap("Зберегти")
        expect(anyContaining("Talked about the trip"), "запис з'явився в історії", timeout: 4)
        snap("card-after-checkin")

        // «Написати»: торкання й утримання
        let write = button("Написати")
        if expect(write, "кнопка «Написати»") {
            write.press(forDuration: 1.2)
            snap("write-menu")
            expect(el("Telegram"), "Telegram у меню «Написати»", timeout: 3)
            expect(el("SMS"), "SMS у меню «Написати»", timeout: 2)
            tapOutside()
        }

        // Решта картки
        scrollCard()
        snap("card-middle")
        scrollCard()
        snap("card-bottom")

        // Редагування
        tap("Змінити")
        expect(el("Редагування"), "редактор контакту")
        snap("editor-existing")
        tap("Скасувати")

        // Родинне дерево
        let treeButton = button("Родинне дерево")
        if scrollToFind(treeButton, "кнопка «Родинне дерево»") {
            treeButton.tap()
            sleep(1)
            snap("family-tree-empty")
            let slot = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", prefix("Додати: %@"))).firstMatch
            if expect(slot, "порожня гілка «Додати: …»") {
                slot.tap()
                snap("add-relative-sheet")
                if tap("Просто ім'я") {
                    typeInto(app.textFields[t("Ім'я")], "Ivan", what: "Ім'я родича")
                    snap("relative-form")
                    tap("Готово")
                    // Аркуш вибору може лишитися відкритим після збереження.
                    sleep(1)
                    snap("family-tree-with-relative")
                    expect(anyContaining("Ivan"), "родич Ivan у дереві")
                }
            }
            tap("Вигляд")
            snap("tree-view-menu")
            tapOutside()
            goBack()
        }

        // Видалення
        tap("Ще")
        snap("more-menu")
        tap("Видалити контакт")
        snap("delete-confirm")
        tap("Видалити")
        sleep(1)
        snap("after-delete")
        if cell(containing: "Olena").exists { fail("Olena лишилася в списку після видалення") }
    }

    // MARK: - 3. Перевірки форми

    @MainActor
    func test03DuplicateWarning() {
        launch()
        tapTab("Контакти")
        tapNav("Додати контакт"); tap("Новий контакт")
        typeInto(app.textFields[t("Ім'я")], "Taras", what: "Ім'я")
        tap("Готово")
        expect(cell(containing: "Taras"), "Taras у списку")

        tapNav("Додати контакт"); tap("Новий контакт")
        typeInto(app.textFields[t("Ім'я")], "Taras", what: "Ім'я (дубль)")
        expect(anyContaining(prefix("Схоже, «%@» уже є в контактах")), "попередження про дубль")
        snap("duplicate-warning")
        tap("Скасувати")

        // Свайп для видалення з підтвердженням
        let row = cell(containing: "Taras")
        if expect(row, "рядок Taras") {
            row.swipeLeft()
            snap("swipe-delete")
            tap("Видалити")
            snap("delete-dialog")
            tap("Видалити")
            sleep(1)
            if cell(containing: "Taras").exists { fail("Taras не видалився свайпом") }
        }
    }

    // MARK: - 4. Демо-дані: увімкнути, пройтися, вимкнути

    @MainActor
    func test04DemoData() {
        launch()
        enableDemo()
        snap("today-demo")

        // Плитки
        let overdueTile = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", t("Прострочені"))).firstMatch
        if expect(overdueTile, "плитка «Прострочені»") {
            overdueTile.tap()
            sleep(1)
            snap("today-after-tile")
        }
        app.swipeDown(); app.swipeDown()

        // Свайп вправо: «Зв'язався»
        let maksym = cell(containing: "Максим")
        if scrollToFind(maksym, "Максим у «Сьогодні»") {
            maksym.swipeRight(velocity: .slow)
            snap("swipe-right")
            let quick = button("Зв'язався")
            if quick.waitForExistence(timeout: 2) { quick.tap() }
            sleep(1)
            snap("after-swipe-right")
            if cell(containing: "Максим").staticTexts.matching(NSPredicate(format: "label CONTAINS %@", prefix("Прострочено на %@"))).firstMatch.exists {
                fail("після «Зв'язався» Максим досі прострочений")
            }
        }

        // Утримання рядка: контекстне меню
        let row = app.cells.containing(NSPredicate(format: "label CONTAINS %@", "Коваленко")).firstMatch
        if scrollToFind(row, "рядок Коваленко") {
            row.press(forDuration: 1.5)
            expect(el("Детальніше…"), "контекстне меню рядка («Детальніше…»)", timeout: 3)
            snap("row-context-menu")
            tapOutside()
        }

        // Важливі дати внизу
        app.swipeUp(); app.swipeUp()
        snap("today-bottom")

        // Контакти
        tapTab("Контакти")
        snap("contacts-demo")
        tap("Групувати за мітками")
        sleep(1)
        snap("contacts-grouped")
        tap("Групувати за мітками")

        // Капсула фільтра (а не рядок контакту, де ця мітка теж є).
        let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Університет"))).firstMatch
        if expect(chip, "мітка «Університет» у фільтрі") {
            chip.tap()
            sleep(1)
            snap("contacts-filtered")
            tap("Скинути фільтр")
        }

        let search = app.searchFields.firstMatch
        if expect(search, "поле пошуку") {
            search.tap()
            search.typeText("zzz")
            sleep(1)
            snap("search-empty")
            let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "Скасувати", "Close", "Закрити"])).firstMatch
            if cancel.exists { cancel.tap() }
        }

        // Картка демо-контакту й дерево
        let andrii = cell(containing: "Андрій")
        if scrollToFind(andrii, "Андрій у контактах") {
            andrii.tap()
            sleep(1)
            snap("demo-card")
            scrollCard()
            snap("demo-card-middle")
            scrollCard()
            snap("demo-card-bottom")
            let tree = button("Родинне дерево")
            if scrollToFind(tree, "«Родинне дерево» в демо-картці") {
                tree.tap()
                sleep(2)
                snap("demo-family-tree")
                goBack()
            }
            goBack()
        }

        // Мітки
        tapTab("Мітки")
        snap("tags-demo")
        let tagRow = cell(containing: t("Близькі друзі"))
        if expect(tagRow, "мітка «Близькі друзі»") {
            tagRow.tap()
            sleep(1)
            snap("tag-editor")
            goBack()
        }
        tap("Нова мітка")
        snap("new-tag-sheet")
        tap("Скасувати")

        // Вимкнути демо
        tapTab("Сьогодні")
        tap("Налаштування")
        toggle("Демо-контакти", expectChange: false)
        snap("remove-demo-confirm")
        tap("Прибрати демо-контакти")
        sleep(1)
        tap("Готово")
        expect(el("Почнімо з ваших людей"), "після вимкнення демо «Сьогодні» знову порожнє")
        snap("today-after-demo-off")
        tapTab("Мітки")
        expect(el("Ще немає міток"), "демо-мітки зникли")
    }

    // MARK: - 5. Тема в Налаштуваннях

    @MainActor
    func test05ThemeSwitch() {
        launch(appearance: nil)
        enableDemo()
        tap("Налаштування")
        for theme in ["Темна", "Світла", "Як у системі"] {
            tap(theme)
            sleep(1)
            snap("settings-theme-\(theme == "Темна" ? "dark" : theme == "Світла" ? "light" : "system")")
        }
        tap("Темна")
        tap("Готово")
        sleep(1)
        snap("today-dark-from-settings")
        tap("Налаштування")
        tap("Як у системі")
        tap("Готово")
    }

    // MARK: - 6. Великий шрифт (Dynamic Type)

    @MainActor
    func test06LargeText() throws {
        try XCTSkipIf(Self.appearance == "dark", "великий шрифт перевіряємо лише у світлій темі")
        launch(extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        snap("today-empty-large")
        enableDemo()
        snap("today-demo-large")
        app.swipeUp()
        snap("today-demo-large-2")
        tapTab("Контакти")
        snap("contacts-large")
        let row = cell(containing: "Дарина")
        if scrollToFind(row, "Дарина в контактах") {
            row.tap()
            sleep(1)
            snap("card-large")
            scrollCard()
            snap("card-large-2")
        }
    }

    // MARK: - Кроки

    @MainActor
    func enableDemo() {
        tapTab("Сьогодні")
        guard tap("Налаштування") else { return }
        let demo = app.switches[t("Демо-контакти")]
        if scrollToFind(demo, "тумблер «Демо-контакти»") {
            toggle("Демо-контакти")
            snap("settings-demo-on")
        }
        tap("Готово")
        sleep(1)
    }
}
