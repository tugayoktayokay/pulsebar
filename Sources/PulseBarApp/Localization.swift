import Foundation
import PulseBarCore

public enum L10n {
    public static let appVersion = "1.0.0"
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

    public static func thermalLabel(_ level: ThermalLevel, lang: AppLanguage) -> String {
        let tr = isTurkish(lang)
        switch level {
        case .nominal: return tr ? "Serin" : "Cool"
        case .fair: return tr ? "Ilık" : "Warm"
        case .serious: return tr ? "Sıcak" : "Hot"
        case .critical: return tr ? "Kritik" : "Critical"
        }
    }
}
