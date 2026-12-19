import SwiftUI
import UIKit
import Contacts
import ContactsUI

/// Системний вибір контакту з адресної книги iPhone.
///
/// Працює без запиту доступу до контактів: людина сама обирає одного, і застосунок
/// отримує лише його. Показується поверх поточного екрана через UIKit, бо в
/// SwiftUI-аркуші цей контролер закривається одразу після появи.
@MainActor
final class AddressBookPicker: NSObject {
    static let shared = AddressBookPicker()

    private var completion: ((ContactDraft) -> Void)?

    func present(_ completion: @escaping (ContactDraft) -> Void) {
        guard let top = Self.topViewController() else { return }
        self.completion = completion
        let picker = CNContactPickerViewController()
        picker.delegate = self
        top.present(picker, animated: true)
    }

    private func deliver(_ draft: ContactDraft) {
        let completion = self.completion
        self.completion = nil
        completion?(draft)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

extension AddressBookPicker: @preconcurrency CNContactPickerDelegate {
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
        let draft = ContactDraft(addressBook: contact)
        // Даємо вибору контакту закритися, перш ніж відкривати наступний екран.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            self?.deliver(draft)
        }
    }

    func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        completion = nil
    }
}

extension ContactDraft {
    /// Чернетка з контакту адресної книги. Кожне поле читається лише якщо воно доступне,
    /// інакше Contacts кидає виняток.
    @MainActor
    init(addressBook cn: CNContact) {
        self.init()
        func has(_ key: String) -> Bool { cn.isKeyAvailable(key) }
        let calendar = Calendar.current

        if has(CNContactGivenNameKey) { firstName = cn.givenName }
        if has(CNContactFamilyNameKey) { lastName = cn.familyName }
        if has(CNContactNicknameKey) { nickname = cn.nickname }

        var organization = ""
        if has(CNContactOrganizationNameKey) { organization = cn.organizationName }
        if firstName.isEmpty && lastName.isEmpty && nickname.isEmpty && !organization.isEmpty {
            firstName = organization
            organization = ""
        }

        if has(CNContactPhoneNumbersKey), let number = cn.phoneNumbers.first {
            phone = number.value.stringValue
        }
        if has(CNContactEmailAddressesKey), let address = cn.emailAddresses.first {
            email = address.value as String
        }
        if has(CNContactSocialProfilesKey),
           let profile = cn.socialProfiles.first(where: { $0.value.service.localizedCaseInsensitiveContains("telegram") }),
           !profile.value.username.isEmpty {
            telegram = "@" + profile.value.username.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        }
        if telegram.isEmpty, has(CNContactInstantMessageAddressesKey),
           let im = cn.instantMessageAddresses.first(where: { $0.value.service.localizedCaseInsensitiveContains("telegram") }),
           !im.value.username.isEmpty {
            telegram = "@" + im.value.username.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        }

        var imageData: Data?
        if has(CNContactImageDataKey) { imageData = cn.imageData }
        if imageData == nil, has(CNContactThumbnailImageDataKey) { imageData = cn.thumbnailImageData }
        if let imageData { photoData = ContactEditorView.downsized(imageData) }

        if has(CNContactBirthdayKey), let b = cn.birthday, let month = b.month, let day = b.day {
            let year = Self.realYear(b.year)
            hasBirthday = true
            birthdayYearKnown = year != nil
            birthday = calendar.date(from: DateComponents(year: year ?? 2000, month: month, day: day)) ?? birthday
        }

        if has(CNContactDatesKey) {
            for labeled in cn.dates {
                let c = labeled.value as DateComponents
                guard let month = c.month, let day = c.day else { continue }
                let year = Self.realYear(c.year)
                let isAnniversary = labeled.label == CNLabelDateAnniversary
                var item = DateDraft()
                item.kind = isAnniversary ? .anniversary : .custom
                if !isAnniversary {
                    let title = labeled.label.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? ""
                    item.title = title.isEmpty ? L("Подія") : title
                }
                item.date = calendar.date(from: DateComponents(year: year ?? 2000, month: month, day: day)) ?? .now
                item.yearKnown = year != nil
                item.repeatsYearly = true
                otherDates.append(item)
            }
        }

        if has(CNContactPostalAddressesKey), let address = cn.postalAddresses.first, !address.value.city.isEmpty {
            fields.append(FieldDraft(label: L("Місто"), value: address.value.city))
        }
        if !organization.isEmpty {
            var work = organization
            if has(CNContactJobTitleKey), !cn.jobTitle.isEmpty { work += ", \(cn.jobTitle)" }
            fields.append(FieldDraft(label: L("Робота"), value: work))
        }
    }

    /// Контакти без року зберігають рік як порожній або як 1604.
    private static func realYear(_ year: Int?) -> Int? {
        guard let year, year > 1800, year != NSDateComponentUndefined else { return nil }
        return year
    }

    /// Переносить дані з адресної книги в чернетку, не чіпаючи частоту, мітки та історію.
    mutating func absorb(_ imported: ContactDraft) {
        firstName = imported.firstName
        lastName = imported.lastName
        if !imported.nickname.isEmpty { nickname = imported.nickname }
        if imported.photoData != nil { photoData = imported.photoData }
        if !imported.phone.isEmpty { phone = imported.phone }
        if !imported.email.isEmpty { email = imported.email }
        if !imported.telegram.isEmpty { telegram = imported.telegram }
        if imported.hasBirthday {
            hasBirthday = true
            birthday = imported.birthday
            birthdayYearKnown = imported.birthdayYearKnown
        }
        otherDates += imported.otherDates
        fields += imported.fields
    }
}

/// Чернетка з адресної книги, яку треба показати в редакторі.
struct ImportedDraft: Identifiable {
    let id = UUID()
    let draft: ContactDraft
}
