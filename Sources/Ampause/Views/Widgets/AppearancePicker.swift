import SwiftUI

struct AppearancePicker: View {
    @Binding var theme: DisplayTheme

    var body: some View {
        HStack(spacing: 9) {
            ForEach(DisplayTheme.allCases, id: \.self) { mode in
                let selected = theme == mode
                Button {
                    theme = mode
                } label: {
                    VStack(spacing: 8) {
                        preview(mode)
                            .aspectRatio(2.12, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(
                                        selected ? Color.accentColor : Color.primary.opacity(0.11),
                                        lineWidth: selected ? 2 : 1)
                            }
                        Text(mode.appearanceLabel).font(.system(size: 12, weight: .medium))
                            .foregroundStyle(selected ? Color.accentColor : Color.primary)
                    }
                    .padding(8)
                    .background(Color.accentColor.opacity(selected ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.appearanceLabel)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func preview(_ mode: DisplayTheme) -> some View {
        Color.clear.overlay {
            if mode != .dark { ThemeThumbnail(dark: false) }
            if mode == .dark {
                ThemeThumbnail(dark: true)
            } else if mode == .system {
                ThemeThumbnail(dark: true)
                    .mask {
                        GeometryReader { geo in
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: geo.size.height))
                                path.addLine(to: CGPoint(x: geo.size.width, y: 0))
                                path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                                path.closeSubpath()
                            }
                        }
                    }
            }
        }
    }
}

private struct ThemeThumbnail: View {
    let dark: Bool

    var body: some View {
        GeometryReader { geo in
            let ink = Color(white: dark ? 0.45 : 0.76)
            let base = Color(white: dark ? 0.17 : 1)
            ZStack(alignment: .bottomTrailing) {
                LinearGradient(
                    colors: dark
                        ? [Color(red: 0.20, green: 0.24, blue: 0.38), Color(red: 0.06, green: 0.07, blue: 0.16)]
                        : [Color(red: 0.78, green: 0.87, blue: 1), Color(red: 0.56, green: 0.72, blue: 0.97)],
                    startPoint: .bottomLeading, endPoint: .topTrailing)
                VStack(spacing: 0) {
                    HStack(spacing: 3) {
                        ForEach([Color.red, .yellow, .green], id: \.self) { color in
                            Circle().fill(color).frame(width: 4.5, height: 4.5)
                        }
                        Spacer()
                    }
                    .padding(.leading, 7).frame(height: 13)
                    .background(Color(white: dark ? 0.24 : 0.93))
                    HStack(spacing: 0) {
                        lines(ink, width: geo.size.width * 0.17)
                            .frame(width: geo.size.width * 0.25).background(Color(white: dark ? 0.15 : 0.89))
                        lines(ink, width: geo.size.width * 0.31).padding(.leading, 7)
                        Spacer(minLength: 0)
                    }
                    .background(base)
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 5))
                .padding(.leading, geo.size.width * 0.1).padding(.top, geo.size.height * 0.17)
            }
        }.accessibilityHidden(true)
    }

    private func lines(_ color: Color, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach([1.0, 0.7, 0.84], id: \.self) { scale in
                Capsule().fill(color).frame(width: width * scale, height: 3)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

extension DisplayTheme {
    fileprivate var appearanceLabel: String {
        switch self {
        case .system: localized("Match System")
        case .light: localized("Light Appearance")
        case .dark: localized("Dark Appearance")
        }
    }
}
