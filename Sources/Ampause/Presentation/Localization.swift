import Foundation

#if AMPAUSE_APP
    // Do not link the SwiftPM lookup that includes the build machine's absolute path.
    let localizationBundle = Bundle.main
#else
    let localizationBundle = Bundle.module
#endif

private let systemLanguage =
    Bundle.preferredLocalizations(
        from: ["en", "ru"], forPreferences: Locale.preferredLanguages
    ).first ?? "en"

var interfaceLanguage: String {
    let choice = LanguageSettings.shared.selection
    return choice == .system ? systemLanguage : choice.rawValue
}

private let strings: [String: Bundle] = {
    var result: [String: Bundle] = [:]
    for code in ["en", "ru"] {
        if let folder = localizationBundle.url(forResource: code, withExtension: "lproj") {
            result[code] = Bundle(url: folder)
        }
    }
    return result
}()

func localized(_ text: String.LocalizationValue) -> String {
    String(localized: text, bundle: strings[interfaceLanguage] ?? localizationBundle)
}
