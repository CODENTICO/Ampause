import SwiftUI

@MainActor
final class UpdateWindow: NSPanel {
    init(model: UpdateViewModel) {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 440, height: 240), styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        title = localized("Ampause Updates")
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isFloatingPanel = true
        let dialog = UpdateDialog(model: model, close: { [weak self] in self?.close() })
            .onChange(of: interfaceLanguage) { [weak self] in self?.title = localized("Ampause Updates") }
            .onGeometryChange(
                for: CGSize.self, of: { $0.size },
                action: { [weak self] size in
                    guard let self, size != contentView?.frame.size else { return }
                    setContentSize(size)
                })
        let host = NSHostingView(rootView: dialog)
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
        setContentSize(host.fittingSize)
    }

    func present(interactive: Bool) {
        title = localized("Ampause Updates")
        if !isVisible { center() }
        if interactive {
            NSApp.activate()
            makeKeyAndOrderFront(nil)
        } else {
            orderFrontRegardless()
        }
    }
}

struct UpdateDialog: View {
    let model: UpdateViewModel
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: AmpauseMark.applicationIcon).resizable().frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: AppMetadata.current.title).foregroundStyle(.secondary)
                }
                Spacer()
            }
            switch model.status {
            case .available(let release):
                let notes = Text(verbatim: release.changes())
                    .textSelection(.enabled).lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                ViewThatFits(in: .vertical) {
                    notes.fixedSize(horizontal: false, vertical: true)
                    ScrollView { notes }
                }
                .frame(maxHeight: 200)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                Text(localized("Ampause will verify the download and restart. macOS may ask for permission."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button(localized("Later"), action: close).keyboardShortcut(.cancelAction)
                    Button(localized("Install Update"), action: model.confirm)
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
            case .installing, .restarting, .checking:
                ProgressView().progressViewStyle(.linear)
            default:
                HStack {
                    Spacer()
                    Button(localized("Close"), action: close).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var title: String {
        switch model.status {
        case .idle: localized("Ampause Updates")
        case .checking: localized("Checking for updates…")
        case .current: localized("Ampause is up to date.")
        case .available(let release): localized("Ampause \(release.version.number) is available")
        case .checkFailed: localized("Couldn’t check for updates. Try again later.")
        case .installing: localized("Downloading and verifying the update…")
        case .restarting: localized("Preparing to restart Ampause…")
        case .invalidUpdate: localized("Couldn’t verify this update. Nothing was installed.")
        case .installFailed: localized("Couldn’t install the update. Try again later.")
        case .moveToApplications: localized("Move Ampause to a writable Applications folder to install updates.")
        }
    }
}
