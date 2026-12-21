import Foundation
import Observation

enum InterfaceLanguage: String {
    case system
    case russian = "ru"
    case english = "en"
}

/// Strings are also requested by background services. Keep the preference in
/// thread-safe defaults and track reads so open SwiftUI views update immediately.
@Observable
final class LanguageSettings: Sendable {
    static let shared = LanguageSettings()
    private static let key = "interfaceLanguage"

    var selection: InterfaceLanguage {
        get {
            access(keyPath: \.selection)
            return UserDefaults.standard.string(forKey: Self.key).flatMap(InterfaceLanguage.init) ?? .system
        }
        set {
            withMutation(keyPath: \.selection) {
                UserDefaults.standard.set(newValue.rawValue, forKey: Self.key)
            }
        }
    }
}
