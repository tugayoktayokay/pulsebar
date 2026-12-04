import Foundation
import PulseBarCore

public enum L10n {
    public static let appVersion = "1.1.0"
    public static let repoURL = URL(string: "https://github.com/tugayoktayokay/pulsebar")!

    public static func isTurkish(_ lang: AppLanguage) -> Bool {
        switch lang {
        case .tr: return true
        case .en: return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("tr")
        }
    }

    public static func t(_ tr: String, _ en: String, lang: AppLanguage) -> String {
        isTurkish(lang) ? tr : en
    }
}
