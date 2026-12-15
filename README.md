# Relivo

Особистий iOS-застосунок для обліку друзів і взаємодії з ними (SwiftUI, iOS 26+, збирається Xcode 27).

## Збірка

Проєкт описано у `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)); `.xcodeproj` генерується, у репозиторії його немає.
Репозиторій публічний, бо для публічних репозиторіїв macOS-раннери GitHub Actions безкоштовні й без ліміту.
GitHub Actions (`.github/workflows/build-ipa.yml`) на macOS-раннері збирає **непідписаний** `Relivo.ipa`:

- для кожного пушу: артефакт `Relivo-ipa-N` на сторінці запуску в Actions;
- для гілки `main`: реліз **latest** у Releases.

## Встановлення на iPhone (Windows + Sideloadly, безкоштовний Apple ID)

1. Скачати `Relivo.ipa` з Releases → latest (або з артефакту запуску в Actions, розпакувати zip).
2. Встановити iTunes і iCloud з сайту Apple (не з Microsoft Store), потім [Sideloadly](https://sideloadly.io).
3. Підключити iPhone кабелем, натиснути «Довіряти» на телефоні.
4. У Sideloadly перетягнути `Relivo.ipa`, ввести Apple ID, натиснути **Start**.
5. На iPhone: Параметри → Приватність і безпека → **Режим розробника** → увімкнути, перезавантажити.
6. Параметри → Загальні → VPN і керування пристроєм → ваш Apple ID → **Довіряти**.

Безкоштовний підпис діє 7 днів: потім повторити крок 4 (дані застосунку зберігаються).
