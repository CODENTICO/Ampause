import AppKit

/// The app icon and menu bar share the same 1024-point master.
enum AmpauseMark {
    private static let center = CGPoint(x: 512, y: 512)
    private static let radius: CGFloat = 275
    private static let stroke: CGFloat = 65

    static func draw(in rect: CGRect, ring: NSColor?, bolt: NSColor?) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        let scale = min(rect.width, rect.height) / (radius * 2 + stroke)
        context.translateBy(x: rect.midX, y: rect.midY)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -center.x, y: -center.y)
        if let ring { drawRing(color: ring, compact: false) }
        if let bolt { drawBolt(color: bolt, compact: false) }
    }

    @MainActor static let applicationIcon = NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { _ in
        drawAppIcon(compact: false)
        return true
    }

    static func drawAppIcon(compact: Bool) {
        let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
        let base = NSBezierPath(roundedRect: rect, xRadius: 188, yRadius: 188)
        NSColor(srgbRed: 0.12, green: 0.125, blue: 0.14, alpha: 1).setFill()
        base.fill()
        drawRing(color: .white, compact: compact)
        drawBolt(color: .white, compact: compact)
    }

    private static func drawRing(color: NSColor, compact: Bool) {
        let ring = NSBezierPath()
        ring.appendArc(withCenter: center, radius: radius, startAngle: 52, endAngle: -245, clockwise: true)
        ring.lineCapStyle = .round
        ring.lineWidth = compact ? 77 : stroke
        color.setStroke()
        ring.stroke()
    }

    private static func drawBolt(color: NSColor, compact: Bool) {
        let bolt = NSBezierPath()
        bolt.move(to: NSPoint(x: 572, y: 686))
        for (x, y) in [(380, 482), (493, 482), (455, 335), (646, 548), (531, 548)] {
            bolt.line(to: NSPoint(x: x, y: y))
        }
        bolt.close()
        bolt.lineWidth = compact ? 38 : 29
        bolt.lineJoinStyle = .round
        color.setFill()
        color.setStroke()
        bolt.fill()
        bolt.stroke()
    }
}
