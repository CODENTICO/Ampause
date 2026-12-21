import AppKit
import SwiftUI

struct PanelAnchor {
    let left: CGFloat
    let top: CGFloat

    init?(button: CGRect, screen: CGRect, visibleFrame: CGRect, width: CGFloat) {
        // The status item's window can exist below the screen while AppKit
        // is still allocating its place in the menu bar.
        guard !button.isEmpty, screen.contains(CGPoint(x: button.midX, y: button.midY)),
            button.maxY >= screen.maxY - button.height
        else { return nil }
        let inset = CGFloat(6)
        left = round(max(visibleFrame.minX + inset, min(button.midX - width / 2, visibleFrame.maxX - width - inset)))
        top = round(min(button.minY, visibleFrame.maxY) - 5)
    }

    func frame(width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: left, y: top - ceil(height), width: width, height: ceil(height))
    }
}

@MainActor
final class PanelWindow: NSPanel {
    private weak var statusButton: NSStatusBarButton?
    private var anchor: PanelAnchor?
    private var size = CGSize(width: PanelSurface.width, height: 330)
    private let model: ChargeViewModel
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(model: ChargeViewModel) {
        self.model = model
        super.init(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        level = .statusBar
        collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary]
        let content = ChargePanel(model: model)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { [weak self] size in
                self?.contentChanged(size)
            }
            // Accept the old window height without centering newly expanded content.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        let host = NSHostingView(rootView: content)
        // The panel is the only owner of its frame. SwiftUI measures the content
        // inside it and always keeps the first row at the top during a resize.
        host.sizingOptions = []
        host.safeAreaRegions = []
        contentView = host
        for event in [
            NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification,
        ] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(statusItemMoved(_:)), name: event, object: nil)
        }
    }

    func present(under button: NSStatusBarButton) {
        statusButton = button
        positionUnderStatusItem()
    }

    @objc private func statusItemMoved(_ notification: Notification) {
        guard let bar = statusButton?.window, notification.object as? NSWindow === bar else { return }
        positionUnderStatusItem()
    }

    private func positionUnderStatusItem() {
        guard let button = statusButton, let bar = button.window, let screen = bar.screen else { return }
        let bounds = bar.convertToScreen(button.convert(button.bounds, to: nil))
        guard
            let placement = PanelAnchor(
                button: bounds, screen: screen.frame,
                visibleFrame: screen.visibleFrame, width: size.width)
        else { return }
        anchor = placement
        contentView?.layoutSubtreeIfNeeded()
        fit()
        guard !isVisible else { return }
        makeKeyAndOrderFront(nil)
        makeFirstResponder(nil)
    }

    private func contentChanged(_ newSize: CGSize) {
        guard newSize.height > 0, newSize.width > 0, newSize != size else { return }
        size = newSize
        fit()
    }

    private func fit() {
        guard let anchor else { return }
        let target = anchor.frame(width: size.width, height: size.height)
        guard target != frame else { return }
        // Resize in the same layout pass. Let AppKit draw once the new bounds have settled.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            setFrame(target, display: false, animate: false)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case ",": model.openSettings?()
            case "r": model.refreshFromMenu()
            case "q": NSApp.terminate(nil)
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { dismissPanel() }

    override func resignKey() {
        super.resignKey()
        dismissPanel()
    }

    func dismissPanel() {
        guard statusButton != nil || anchor != nil else { return }
        statusButton = nil
        anchor = nil
        orderOut(nil)
        onDismiss?()
    }
}
