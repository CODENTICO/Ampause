import SwiftUI

struct PanelNote: View {
    let text: String
    @Environment(\.panelPalette) private var palette

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct PanelNotice: View {
    let text: String
    var dismiss: (() -> Void)? = nil
    @Environment(\.panelPalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(palette.warning).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            if let dismiss {
                Spacer()
                Button(localized("Close"), systemImage: "xmark", action: dismiss)
                    .labelStyle(.iconOnly).buttonStyle(.plain)
            }
        }
        .font(.system(size: 12))
        .padding(.bottom, 10)
    }
}
