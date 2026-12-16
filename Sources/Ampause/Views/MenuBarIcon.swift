import AppKit

enum MenuBarIcon {
    static let diameter: CGFloat = 17
    private static let gap: CGFloat = 2.5

    static func image(percentage: Int?, includeBolt: Bool = true) -> NSImage {
        let line = percentage.map { value in
            CTLineCreateWithAttributedString(
                NSAttributedString(
                    string: "\(value)%",
                    attributes: [
                        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                        .foregroundColor: NSColor.black,
                    ]))
        }
        let labelWidth = line.map { CGFloat(CTLineGetTypographicBounds($0, nil, nil, nil)) } ?? 0
        let width = line == nil ? diameter : ceil(diameter + gap + labelWidth)
        let size = CGSize(width: width, height: diameter)
        // Keep the ring and digits under AppKit’s menu bar tint, even with a colored bolt.
        let image = NSImage(size: size, flipped: false) { bounds in
            let mark = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            AmpauseMark.draw(in: mark, ring: .black, bolt: includeBolt ? .black : nil)
            if let line, let context = NSGraphicsContext.current?.cgContext {
                let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
                context.textMatrix = .identity
                context.textPosition = CGPoint(x: mark.maxX + gap, y: bounds.midY - ink.midY)
                CTLineDraw(line, context)
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
