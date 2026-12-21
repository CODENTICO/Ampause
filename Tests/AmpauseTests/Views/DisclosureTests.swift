import AppKit
import SwiftUI
import Testing

@testable import Ampause

@MainActor
func verifyDischargeDisclosure(_ panel: PanelWindow, model: ChargeViewModel, screen: NSScreen) async throws {
    let view = try #require(panel.contentView)
    let start = panel.frame
    let initial = try panelBitmap(view, dark: true)
    let scale = CGFloat(initial.pixelsWide) / view.bounds.width
    // The collapsed panel ends with two 32 pt actions and a 9 pt bottom inset.
    let rowCenter = start.height - 9 - 32 - 16
    let header = headerSamples(initial, scale: scale)
    let original = try chevronBounds(initial, scale: scale, rowCenter: rowCenter)
    #expect(original.height > original.width)

    for expanded in [true, false, true, false] {
        model.toggleDischargeOptions()
        // Check the first layout before yielding to the next run loop iteration.
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
        let frame = panel.frame
        #expect(expanded ? frame.height > start.height : frame == start)
        #expect(frame.maxY == start.maxY)
        #expect(frame.minX == start.minX)
        #expect(screen.frame.contains(frame))

        for sample in 0...12 {
            if sample > 0 { try await Task.sleep(for: .milliseconds(12)) }
            #expect(panel.isVisible)
            #expect(panel.frame == frame)
            guard [0, 1, 4, 12].contains(sample) else { continue }
            let image = try panelBitmap(view, dark: true)
            let arrow = try chevronBounds(image, scale: scale, rowCenter: rowCenter)
            #expect(abs(arrow.midY - original.midY) <= 1)
            #expect(abs(arrow.midX - original.midX) <= 1)
            #expect(expanded ? arrow.width > arrow.height : arrow.height > arrow.width)
            let unchanged = headerSamples(image, scale: scale) == header
            #expect(unchanged)
        }
    }
}

// Sample the battery and percentage, excluding the settings button's hover state.
@MainActor
private func headerSamples(_ image: NSBitmapImageRep, scale: CGFloat) -> [NSColor?] {
    stride(from: 4, to: 54, by: 4).flatMap { y in
        stride(from: 4, to: 180, by: 4).map { x in
            image.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))
        }
    }
}

// Read the rendered symbol, since the window frame alone cannot detect a moving overlay.
@MainActor
private func chevronBounds(_ image: NSBitmapImageRep, scale: CGFloat, rowCenter: CGFloat) throws -> CGRect {
    let x = image.pixelsWide - Int(23 * scale)
    let y = Int(rowCenter * scale)
    let radius = Int(10 * scale)
    var bounds = CGRect.null
    for i in (x - radius)...(x + radius) {
        for j in (y - radius)...(y + radius) {
            guard let color = image.colorAt(x: i, y: j)?.usingColorSpace(.sRGB),
                color.brightnessComponent > 0.45
            else { continue }
            bounds = bounds.union(CGRect(x: i, y: j, width: 1, height: 1))
        }
    }
    try #require(!bounds.isNull, "The disclosure chevron left its row")
    return bounds.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
}

// Exercise SwiftUI hit testing in the test window, including the empty space
// beyond a short label. Activating a button by accessibility ID would miss this.
@MainActor
func verifySettingsDisclosures() throws {
    let window = NSWindow(contentRect: .zero, styleMask: .titled, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }

    func click(x: CGFloat, fromTop y: CGFloat) throws {
        let content = try #require(window.contentView)
        let point = CGPoint(x: x, y: content.isFlipped ? y : content.bounds.height - y)
        func event(_ type: NSEvent.EventType) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: type, location: content.convert(point, to: nil), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        let up = try event(.leftMouseUp)
        NSApp.postEvent(up, atStart: true)
        window.sendEvent(try event(.leftMouseDown))
        if let release = window.nextEvent(matching: .leftMouseUp, until: Date(), inMode: .default, dequeue: true) {
            window.sendEvent(release)
        }
    }

    for sidebar in [false, true] {
        var taps = 0
        let row = SettingsDisclosure(title: "Question", isExpanded: true, sidebar: sidebar) {
            taps += 1
        } content: {
            Text("Answer").textSelection(.enabled).frame(height: 32)
        }
        let content = NSHostingView(rootView: row.frame(width: 340))
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.displayIfNeeded()
        content.layoutSubtreeIfNeeded()
        let height = content.bounds.height - 32
        #expect(height >= (sidebar ? 29 : 44))
        // The text, trailing space, and chevron each toggle exactly once.
        try click(x: 50, fromTop: height / 2)
        #expect(taps == 1)
        try click(x: content.bounds.maxX - 6, fromTop: height - 4)
        #expect(taps == 2)
        try click(x: sidebar ? 11 : 22, fromTop: height / 2)
        #expect(taps == 3)
        try click(x: 25, fromTop: height + 16)
        #expect(taps == 3)
    }

    // Click the empty trailing space of each About row without launching a browser.
    let navigation = SettingsNavigation()
    var destinations: [String] = []
    let about = VStack(spacing: 19) { AboutSettings(navigation: navigation) }
        .frame(width: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .transaction { $0.disablesAnimations = true }
        .environment(
            \.openURL,
            OpenURLAction { url in
                destinations.append(url.absoluteString)
                return .handled
            })
    let content = NSHostingView(rootView: about)
    window.contentView = content
    window.setContentSize(content.fittingSize)
    window.displayIfNeeded()
    content.layoutSubtreeIfNeeded()
    let x = content.bounds.maxX - 36
    try click(x: x, fromTop: 129)
    #expect(navigation.page == .history)
    try click(x: x, fromTop: 174)
    try click(x: x, fromTop: 219)
    #expect(destinations == ["https://codentico.tech/", "https://github.com/CODENTICO/Ampause"])

    // Expand the last row from its trailing space and collapse it from its title.
    let collapsed = content.fittingSize
    let disclaimerY = collapsed.height - 22
    try click(x: x, fromTop: disclaimerY)
    content.layoutSubtreeIfNeeded()
    let expanded = content.fittingSize
    try #require(expanded.height > collapsed.height)
    window.setContentSize(expanded)
    for dark in [false, true] {
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        content.layoutSubtreeIfNeeded()
        let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        let standard = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
        let png = try #require(standard.representation(using: .png, properties: [:]))
        let name = "\(interfaceLanguage)-disclaimer\(dark ? "-dark" : "").png"
        try png.write(to: URL(fileURLWithPath: ".build/\(name)"))
    }
    try click(x: 80, fromTop: disclaimerY)
    content.layoutSubtreeIfNeeded()
    #expect(content.fittingSize == collapsed)
}
