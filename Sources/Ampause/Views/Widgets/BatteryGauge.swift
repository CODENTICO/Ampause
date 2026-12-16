import SwiftUI

struct BatteryGauge: View {
    let level: Int
    let charging: Bool
    let indicator: ChargeIndicator
    @Environment(\.panelPalette) private var palette
    private let housing = CGSize(width: 35.5, height: 19)
    private let inset: CGFloat = 2.5

    private var fill: some View {
        let fraction = CGFloat(min(100, max(0, level))) / 100
        return RoundedRectangle(cornerRadius: 2.75)
            .frame(width: (housing.width - 2 * inset) * fraction, height: housing.height - 2 * inset)
            .padding(.leading, inset)
            .frame(width: housing.width, alignment: .leading)
    }

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(palette.gaugeOutline, lineWidth: 1.5)
                fill.foregroundStyle(palette.gaugeFill(indicator))
                if charging {
                    // Keep the bolt legible on both sides of the fill boundary.
                    let bolt = Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold))
                    bolt.foregroundStyle(.primary)
                    bolt.foregroundStyle(palette.boltOnFill(indicator))
                        .frame(width: housing.width, height: housing.height)
                        .mask { fill }
                }
            }
            .frame(width: housing.width, height: housing.height)
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2)
                .fill(palette.gaugeOutline).frame(width: 2, height: 6)
        }
        .accessibilityHidden(true)
    }
}
