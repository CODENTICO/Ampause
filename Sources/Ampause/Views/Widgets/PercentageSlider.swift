import SwiftUI

struct PercentageSlider: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        Slider(
            value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }),
            in: Double(range.lowerBound)...Double(range.upperBound)
        ) { Text(title) }
        .labelsHidden()
        .accessibilityValue(Text(verbatim: "\(value)%"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + 1)
            case .decrement: value = max(range.lowerBound, value - 1)
            @unknown default: break
            }
        }
    }
}
