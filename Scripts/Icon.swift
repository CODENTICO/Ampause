import AppKit

// Render all standard macOS iconset sizes from the shared mark.
enum IconError: Error {
    case missingDestination, bitmap, drawingContext, encoding
}

@main
struct AppIconGenerator {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw IconError.missingDestination }
        let destination = URL(fileURLWithPath: CommandLine.arguments[1])
        for points in [16, 32, 128, 256, 512] {
            for multiplier in [1, 2] {
                let filename = "icon_\(points)x\(points)" + (multiplier == 2 ? "@2x" : "") + ".png"
                try icon(points * multiplier).write(to: destination.appendingPathComponent(filename))
            }
        }
    }

    private static func icon(_ side: Int) throws -> Data {
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)
        else { throw IconError.bitmap }
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { throw IconError.drawingContext }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        defer { NSGraphicsContext.restoreGraphicsState() }
        let g = context.cgContext
        let scale = CGFloat(side) / 1024
        g.scaleBy(x: scale, y: scale)

        let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
        let base = NSBezierPath(roundedRect: rect, xRadius: 188, yRadius: 188)
        NSColor(srgbRed: 0.12, green: 0.125, blue: 0.14, alpha: 1).setFill()
        base.fill()
        AmpauseMark.draw(color: .white, compact: side <= 32)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw IconError.encoding }
        return png
    }
}
