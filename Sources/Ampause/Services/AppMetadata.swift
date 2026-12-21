import Foundation

struct AppVersion: Comparable, Sendable {
    let number: String
    private let parts: [Int]

    init?(_ number: String) {
        let fields = number.split(separator: ".", omittingEmptySubsequences: false)
        let values = fields.compactMap { Int($0) }
        guard fields.count == 3, values.count == 3, values.allSatisfy({ $0 >= 0 }),
            values.map(String.init).joined(separator: ".") == number
        else { return nil }
        self.number = number
        parts = values
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}

/// Only the installed bundle supplies metadata at runtime. The SwiftPM test host
/// has its own plist, so use the same packaging inputs for unbundled builds.
struct AppMetadata: Sendable {
    let version: AppVersion?
    let identifier: String?
    let executable: String?
    let minimumSystemVersion: String?
    let updatePublicKey: Data?

    init(info: [String: Any]?) {
        version = (info?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
        identifier = info?["CFBundleIdentifier"] as? String
        executable = info?["CFBundleExecutable"] as? String
        minimumSystemVersion = info?["LSMinimumSystemVersion"] as? String
        updatePublicKey = (info?["AmpauseUpdatePublicKey"] as? String).flatMap { Data(base64Encoded: $0) }
    }

    init(plist: URL) throws {
        let data = try Data(contentsOf: plist)
        self.init(info: try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    #if AMPAUSE_APP
        static let current = Self(info: Bundle.main.infoDictionary)
    #else
        static let current =
            (try? Self(plist: AppResources.root.appendingPathComponent("Resources/Info.plist"))) ?? Self(info: nil)
    #endif

    var isRunningBundle: Bool {
        guard let identifier, let executable else { return false }
        return Bundle.main.bundleIdentifier == identifier && Bundle.main.executableURL?.lastPathComponent == executable
    }
}

enum AppResources {
    #if AMPAUSE_APP
        private static let root = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources")
        static let license = text("LICENSE.txt")
    #else
        // Never include a build-machine path in the distributed binary.
        fileprivate static let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        static let license = text("LICENSE")
    #endif
    static let history = text("CHANGELOG.md")

    private static func text(_ name: String) -> String {
        (try? String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)) ?? ""
    }
}
