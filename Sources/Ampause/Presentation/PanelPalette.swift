import SwiftUI

extension EnvironmentValues {
    // Resolve from the hosting window so native controls and SwiftUI share one appearance.
    var panelPalette: PanelPalette {
        PanelPalette(scheme: colorScheme, contrast: colorSchemeContrast)
    }
}

struct PanelPalette {
    let scheme: ColorScheme
    let contrast: ColorSchemeContrast

    private var dark: Bool { scheme == .dark }
    private var increased: Bool { contrast == .increased }

    var surface: Color { Color(white: dark ? 0.145 : 0.982) }
    var secondaryText: Color {
        if increased { return .primary }
        return Color(white: dark ? 0.71 : 0.39)
    }
    var border: Color { .primary.opacity(increased ? 0.6 : 0.13) }
    var gaugeOutline: Color { .primary.opacity(increased ? 0.85 : 0.42) }
    var disabledText: Color { Color(nsColor: .disabledControlTextColor) }
    var warning: Color { Color(nsColor: .systemOrange) }
    var hover: Color { .primary.opacity(increased ? 0.13 : 0.065) }
    var pressed: Color { .primary.opacity(increased ? 0.22 : 0.13) }

    func gaugeFill(_ indicator: ChargeIndicator) -> Color {
        guard let color = indicator.color(dark: dark) else { return .primary }
        return Color(nsColor: color)
    }

    func boltOnFill(_ indicator: ChargeIndicator) -> Color {
        indicator == .neutral ? surface : Color(white: 0.08)
    }
}
