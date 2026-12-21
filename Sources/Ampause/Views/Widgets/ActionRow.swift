import SwiftUI

struct ActionRow: View {
    let title: String
    let icon: String
    var expanded: Bool? = nil
    let perform: () -> Void
    @Environment(\.panelPalette) private var palette
    private let inset: CGFloat = 9

    var body: some View {
        Button(action: perform) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 16).accessibilityHidden(true)
                Text(title)
                Spacer(minLength: 0)
                if let expanded {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 12, height: 12)
                        .contentTransition(.identity)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, inset)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .padding(.horizontal, -inset)
    }
}

struct RowButtonStyle: ButtonStyle {
    var inset = EdgeInsets()
    var cornerRadius: CGFloat = 6
    var highlighted = false
    @Environment(\.panelPalette) private var palette
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let feedback = configuration.isPressed ? palette.pressed : (enabled && hovering ? palette.hover : .clear)
        configuration.label
            .foregroundStyle(enabled ? Color.primary : palette.disabledText)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(highlighted ? Color.accentColor.opacity(0.09) : .clear)
                    .fill(feedback)
                    .padding(inset)
            }
            .onHover { hovering = $0 }
    }
}
