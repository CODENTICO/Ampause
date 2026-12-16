import SwiftUI

struct PanelSurface: ViewModifier {
    static let width: CGFloat = 326
    static let horizontalInset: CGFloat = 17
    @Environment(\.panelPalette) private var palette
    private let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    func body(content: Content) -> some View {
        content
            .font(.system(size: 13))
            .padding(.horizontal, Self.horizontalInset)
            .padding(.bottom, 9)
            .frame(width: Self.width)
            .fixedSize(horizontal: false, vertical: true)
            .background(palette.surface)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(palette.border, lineWidth: 0.5).allowsHitTesting(false)
            }
    }
}
