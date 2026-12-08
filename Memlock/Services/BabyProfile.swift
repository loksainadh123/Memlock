import SwiftUI
import UIKit

/// The baby's name, birthday and photo. Small settings live in UserDefaults;
/// the photo is a small JPEG in Application Support. All of it stays on this iPhone.
@MainActor @Observable
final class BabyProfile {
    private(set) var name: String
    private(set) var birthday: Date?
    private(set) var photo: UIImage?

    var hasProfile: Bool { !name.isEmpty || birthday != nil }

    init() {
        let defaults = UserDefaults.standard
        name = defaults.string(forKey: Prefs.babyName) ?? ""
        let seconds = defaults.double(forKey: Prefs.babyBirthday)
        birthday = seconds > 0 ? Date(timeIntervalSince1970: seconds) : nil
        photo = (try? Data(contentsOf: Self.photoURL)).flatMap(UIImage.init(data:))
    }

    func update(name: String, birthday: Date?, photo: UIImage?) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.birthday = birthday
        self.photo = photo

        let defaults = UserDefaults.standard
        defaults.set(self.name, forKey: Prefs.babyName)
        defaults.set(birthday?.timeIntervalSince1970 ?? 0, forKey: Prefs.babyBirthday)
        if let data = photo?.jpegData(compressionQuality: 0.85) {
            try? FileManager.default.createDirectory(at: Self.photoURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? data.write(to: Self.photoURL, options: [.atomic, .completeFileProtection])
        } else {
            try? FileManager.default.removeItem(at: Self.photoURL)
        }
    }

    // MARK: Ages

    /// "3 weeks old" on `date`, or nil without a birthday (or before birth).
    func age(at date: Date = .now) -> String? {
        birthday.flatMap { BabyAge.text(birthday: $0, at: date) }
    }

    /// "Day 23 · 3 weeks old".
    func fullAge(at date: Date = .now) -> String? {
        birthday.flatMap { BabyAge.fullText(birthday: $0, at: date) }
    }

    private static var photoURL: URL {
        URL.applicationSupportDirectory.appending(path: "baby.jpg")
    }
}
