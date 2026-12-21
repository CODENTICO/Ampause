import SwiftUI

extension Color {
    static func settingsGroupTint(for scheme: ColorScheme) -> Color {
        .primary.opacity(scheme == .dark ? 0.065 : 0.041)
    }
}

struct SettingsGroup<Content: View>: View {
    private let title: String?
    private let spacing: CGFloat
    private let inset: CGFloat
    private let content: Content
    @Environment(\.colorScheme) private var scheme

    init(_ title: String? = nil, spacing: CGFloat = 14, inset: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.inset = inset
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            if let title { Text(title).font(.system(size: 14, weight: .semibold)).accessibilityAddTraits(.isHeader) }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(inset)
        .background(Color.settingsGroupTint(for: scheme), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SettingsRow<Control: View>: View {
    let icon: String
    let label: String
    let detail: String?
    let control: Control

    init(_ icon: String, _ label: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.icon = icon
        self.label = label
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14)).foregroundStyle(Color.accentColor)
                .frame(width: 27, height: 27)
                .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.system(size: 13.5)).fixedSize(horizontal: false, vertical: true)
                if let detail { SettingsCaption(detail) }
            }
            Spacer(minLength: 0)
            control.labelsHidden()
        }
    }
}

struct SettingsSwitch: View {
    let icon: String
    let title: String
    let explanation: String
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(icon, title, detail: explanation) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch).accessibilityHint(explanation)
        }
    }
}

struct SettingsCaption: View {
    private let text: String
    @Environment(\.panelPalette) private var palette
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(palette.secondaryText)
            .lineSpacing(1).fixedSize(horizontal: false, vertical: true)
    }
}

private enum SettingsItem {
    static let inset: CGFloat = 16
    static let iconWidth: CGFloat = 22
    static let spacing: CGFloat = 10
    static let linkVerticalInset: CGFloat = 14

    // Inset the highlight without shrinking the clickable area.
    static func style(expanded: Bool = false) -> RowButtonStyle {
        RowButtonStyle(
            inset: EdgeInsets(top: 4, leading: 6, bottom: 4, trailing: 6), cornerRadius: 10, highlighted: expanded)
    }
}

extension View {
    fileprivate func settingsLinkStyle() -> some View {
        buttonStyle(SettingsItem.style())
            .padding(.horizontal, -SettingsItem.inset)
            .padding(.vertical, -SettingsItem.linkVerticalInset)
    }
}

struct SettingsLink: View {
    let title: String
    var icon = "questionmark.circle"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SettingsLinkLabel(title: title, icon: icon, showsChevron: true)
        }
        .settingsLinkStyle()
    }
}

struct SettingsExternalLink: View {
    let title: String
    let icon: String
    let destination: URL

    var body: some View {
        Link(destination: destination) {
            SettingsLinkLabel(title: title, icon: icon, showsChevron: false)
        }
        .settingsLinkStyle()
    }
}

private struct SettingsLinkLabel: View {
    let title: String
    let icon: String
    let showsChevron: Bool

    var body: some View {
        HStack(spacing: SettingsItem.spacing) {
            Image(systemName: icon).frame(width: SettingsItem.iconWidth).accessibilityHidden(true)
            Text(title).font(.system(size: 13.5))
            Spacer()
            if showsChevron {
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, SettingsItem.inset).padding(.vertical, SettingsItem.linkVerticalInset)
        .contentShape(Rectangle())
    }
}

struct SettingsDisclosureText: View {
    let text: String
    @Environment(\.panelPalette) private var palette

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 13)).foregroundStyle(palette.secondaryText)
            .lineSpacing(4).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, SettingsItem.inset + SettingsItem.iconWidth + SettingsItem.spacing)
            .padding(.trailing, SettingsItem.inset)
            .padding(.top, 8).padding(.bottom, 18)
    }
}

/// The entire heading is one button. Keep the content outside the button so
/// text selection and links in an open section never toggle it.
struct SettingsDisclosure<Content: View>: View {
    let title: String
    let isExpanded: Bool
    var sidebar = false
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.panelPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: sidebar ? 7 : SettingsItem.spacing) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: sidebar ? 10 : 11, weight: .semibold))
                        .frame(width: sidebar ? 12 : SettingsItem.iconWidth, height: 12)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isExpanded)
                        .foregroundStyle(!sidebar && isExpanded ? Color.accentColor : palette.secondaryText)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.system(size: sidebar ? 11.5 : 13.5))
                        .fontWeight(sidebar ? .semibold : (isExpanded ? .medium : .regular))
                        .foregroundStyle(sidebar ? palette.secondaryText : Color.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, sidebar ? 5 : SettingsItem.inset)
                .padding(.vertical, sidebar ? 4 : 10)
                .frame(maxWidth: .infinity, minHeight: sidebar ? 29 : 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(sidebar ? RowButtonStyle() : SettingsItem.style(expanded: isExpanded))
            .accessibilityValue(isExpanded ? localized("Expanded") : localized("Collapsed"))
            if isExpanded {
                content()
            }
        }
    }
}
