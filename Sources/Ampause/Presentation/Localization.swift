import Foundation

#if AMPAUSE_APP
    // The app ships with its language folders directly inside Contents/Resources.
    // Do not link the SwiftPM lookup that includes the build machine's absolute path.
    private let strings = Bundle.main
#else
    // Command-line hosts can restrict bundled languages to English. Select the
    // user's preferred language explicitly for SwiftPM commands and tests.
    let localizationBundle = Bundle.module
    let interfaceLanguage =
        Bundle.preferredLocalizations(
            from: localizationBundle.localizations,
            forPreferences: Locale.preferredLanguages
        ).first ?? "en"

    private let strings: Bundle = {
        guard let folder = localizationBundle.url(forResource: interfaceLanguage, withExtension: "lproj"),
            let language = Bundle(url: folder)
        else { return localizationBundle }
        return language
    }()
#endif

func localized(_ text: String.LocalizationValue) -> String {
    String(localized: text, bundle: strings)
}
