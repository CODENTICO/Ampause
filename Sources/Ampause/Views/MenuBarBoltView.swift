import AppKit

/// A noninteractive overlay lets AppKit tint the template independently of the bolt.
final class MenuBarBoltView: NSView {
    var indicator: ChargeIndicator = .neutral {
        didSet {
            isHidden = indicator == .neutral
            needsDisplay = true
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        guard let color = indicator.color(dark: dark), let button = superview as? NSStatusBarButton,
            let image = button.cell?.imageRect(forBounds: button.bounds)
        else { return }
        let frame = convert(image, from: button)
        let side = MenuBarIcon.diameter
        let mark = CGRect(x: frame.minX, y: frame.midY - side / 2, width: side, height: side)
        AmpauseMark.draw(in: mark, ring: nil, bolt: color)
    }
}
