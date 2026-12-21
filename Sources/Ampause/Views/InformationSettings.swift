import SwiftUI

struct HelpSettings: View {
    let navigation: SettingsNavigation

    var body: some View {
        SettingsGroup(spacing: 0, inset: 0) {
            ForEach(HelpTopic.allCases) { topic in
                if topic != HelpTopic.allCases.first { Divider().padding(.horizontal, 16) }
                SettingsDisclosure(title: topic.question, isExpanded: navigation.topic == topic) {
                    navigation.topic = navigation.topic == topic ? nil : topic
                } content: {
                    SettingsDisclosureText(text: topic.answer)
                }
                .id(topic)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct HistorySettings: View {
    var body: some View {
        let releases = VersionEntry.parse(AppResources.history, language: interfaceLanguage)
        if releases.isEmpty {
            SettingsGroup { Text(localized("Version history is unavailable.")) }
        }
        ForEach(releases) { release in
            SettingsGroup("Ampause \(release.id)") {
                Text(verbatim: release.notes).lineSpacing(4).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct AboutSettings: View {
    let navigation: SettingsNavigation

    var body: some View {
        SettingsGroup {
            HStack(spacing: 16) {
                Image(nsImage: AmpauseMark.applicationIcon).resizable().frame(width: 76, height: 76)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Ampause").font(.title.bold())
                    Text(verbatim: AppMetadata.current.title)
                    SettingsCaption("© 2026 CODENTICO")
                }
            }
            Divider()
            SettingsLink(title: localized("Version History"), icon: "clock.arrow.circlepath") {
                navigation.select(.history)
            }
            Divider()
            SettingsExternalLink(
                title: localized("Developer Website"), icon: "globe",
                destination: URL(string: "https://codentico.tech/")!)
            Divider()
            SettingsExternalLink(
                title: localized("View on GitHub"), icon: "arrow.up.right.square",
                destination: URL(string: "https://github.com/CODENTICO/Ampause")!)
        }
        SettingsGroup(spacing: 0, inset: 0) {
            AboutDisclosure(title: localized("License") + " BSD 2-Clause", text: AppResources.license)
            Divider().padding(.horizontal, 16)
            AboutDisclosure(title: localized("Warranty Disclaimer"), text: localized("Warranty Disclaimer Text"))
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

private struct AboutDisclosure: View {
    let title: String
    let text: String
    @State private var expanded = false

    var body: some View {
        SettingsDisclosure(title: title, isExpanded: expanded) {
            expanded.toggle()
        } content: {
            SettingsDisclosureText(text: text)
        }
    }
}
