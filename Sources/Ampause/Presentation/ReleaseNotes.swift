import Foundation

extension AppRelease {
    func changes(language: String = interfaceLanguage) -> String {
        ReleaseNotes.changes(in: notes, language: language)
    }
}

enum ReleaseNotes {
    static func changes(in notes: String, language: String) -> String {
        let lines = notes.components(separatedBy: .newlines)
        let heading = language.hasPrefix("ru") ? "### Русский" : "### English"
        let start = lines.firstIndex(of: heading) ?? lines.firstIndex(of: "### English")
        let section = start.map { lines.dropFirst($0 + 1).prefix { !$0.hasPrefix("### ") } } ?? lines[...]
        return section.map { line in
            let text = line.replacingOccurrences(of: "**", with: "")
            return text.hasPrefix("- ") ? "• " + text.dropFirst(2) : text
        }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension AppMetadata {
    var title: String { version.map { "Ampause \($0.number)" } ?? "Ampause" }
}

struct VersionEntry: Identifiable {
    let id: String
    let notes: String

    static func parse(_ text: String, language: String) -> [Self] {
        text.components(separatedBy: "\n## v").dropFirst().compactMap { block in
            let parts = block.split(separator: "\n", maxSplits: 1)
            guard parts.count == 2, let version = AppVersion(String(parts[0])) else { return nil }
            let notes = ReleaseNotes.changes(in: String(parts[1]), language: language)
            guard !notes.isEmpty else { return nil }
            return Self(id: version.number, notes: notes)
        }
    }
}
