import SwiftUI

final class Lang: ObservableObject {
    @Published var isArabic: Bool {
        didSet { UserDefaults.standard.set(isArabic, forKey: "tayf.lang.ar") }
    }
    init() {
        // English is the default; Arabic on demand. TAYF_LANG=ar is only used by CI screenshots.
        if ProcessInfo.processInfo.environment["TAYF_LANG"] == "ar" { isArabic = true }
        else { isArabic = UserDefaults.standard.bool(forKey: "tayf.lang.ar") }
    }
    func t(_ key: String) -> String {
        guard let v = StringTable.all[key] else { return key }
        return isArabic ? v.ar : v.en
    }
}
