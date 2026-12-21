import SwiftUI

@MainActor
final class SettingsWindow: NSWindow, NSWindowDelegate {
    let navigation = SettingsNavigation()
    var onVisiblePage: ((SettingsPage?) -> Void)?

    init(model: ChargeViewModel) {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 786, height: 592),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        title = localized("Ampause Settings")
        titlebarSeparatorStyle = .line
        isReleasedWhenClosed = false
        delegate = self
        navigation.onPageChange = { [weak self] in self?.reportPage() }
        let settings = SettingsView(model: model, navigation: navigation) { [weak self] title in
            self?.title = title
        }
        let host = NSHostingView(rootView: settings)
        host.sizingOptions = []
        contentView = host
        contentMinSize = NSSize(width: 720, height: 476)
        center()
    }

    func present() {
        if isMiniaturized { deminiaturize(nil) }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        reportPage()
    }

    private func reportPage() {
        onVisiblePage?(isVisible && !isMiniaturized ? navigation.page : nil)
    }

    func windowWillClose(_ notification: Notification) { onVisiblePage?(nil) }
    func windowDidMiniaturize(_ notification: Notification) { onVisiblePage?(nil) }
    func windowDidDeminiaturize(_ notification: Notification) { reportPage() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "f":
                navigation.focusSearch()
                if let editor = firstResponder as? NSTextView, editor.isFieldEditor { editor.selectAll(nil) }
            case "a": return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: firstResponder, from: self)
            case "c": return NSApp.sendAction(#selector(NSText.copy(_:)), to: firstResponder, from: self)
            case "x": return NSApp.sendAction(#selector(NSText.cut(_:)), to: firstResponder, from: self)
            case "v": return NSApp.sendAction(#selector(NSText.paste(_:)), to: firstResponder, from: self)
            case "w": performClose(nil)
            case "[": navigation.back()
            case "]": navigation.forward()
            case ",": present()
            case "q": NSApp.terminate(nil)
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct SettingsView: View {
    let model: ChargeViewModel
    let navigation: SettingsNavigation
    let updateTitle: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(navigation: navigation)
                .frame(width: 211)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.25).background(.primary.opacity(0.065)))
            Divider()
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 19) {
                        HStack {
                            Text(navigation.page.title)
                                .font(.system(size: 18, weight: .bold)).accessibilityAddTraits(.isHeader)
                                .fixedSize()
                            if navigation.page == .statistics {
                                Spacer()
                                StatisticsPeriodPicker(statistics: model.statistics)
                            }
                        }
                        switch navigation.page {
                        case .general: GeneralSettings(model: model)
                        case .menuBar: MenuBarSettings(model: model, navigation: navigation)
                        case .battery: BatterySettings(model: model, navigation: navigation)
                        case .statistics: StatisticsSettings(statistics: model.statistics)
                        case .energy: EnergySettings(model: model, navigation: navigation)
                        case .help: HelpSettings(navigation: navigation)
                        case .history: HistorySettings()
                        case .about: AboutSettings(navigation: navigation)
                        }
                    }
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(21).frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(navigation.page)
                .onChange(of: navigation.topic, initial: true) {
                    if navigation.page == .help, let topic = navigation.topic {
                        reader.scrollTo(topic)
                    }
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: interfaceLanguage) {
            updateTitle(localized("Ampause Settings"))
            model.onRefresh?()
        }
    }
}

private struct SettingsSidebar: View {
    @Bindable var navigation: SettingsNavigation
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(localized("Search Settings"), text: $navigation.search)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit {
                        if let first = SettingsPage.allCases.first(where: { $0.matches(navigation.search) }) {
                            choose(first)
                        }
                    }
                if !navigation.search.isEmpty {
                    Button {
                        navigation.search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(localized("Clear Search"))
                }
            }
            .onExitCommand {
                navigation.search = ""
                focused = false
            }
            .padding(.horizontal, 7).frame(height: 27)
            .background(.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Color.accentColor : .clear, lineWidth: 2))
            .padding(.horizontal, 7).padding(.vertical, 11)
            .onChange(of: navigation.searchRequest, initial: true) {
                if navigation.searchRequest > 0 { focused = true }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    let matches = SettingsPage.allCases.filter { $0.matches(navigation.search) }
                    ForEach(SettingsSection.allCases, id: \.self) { section in
                        let pages = matches.filter { $0.section == section }
                        if !pages.isEmpty {
                            SettingsDisclosure(
                                title: section.title, isExpanded: navigation.isExpanded(section), sidebar: true
                            ) {
                                navigation.toggle(section)
                            } content: {
                                ForEach(pages) { page in pageButton(page) }
                            }
                        }
                    }
                    if matches.isEmpty {
                        Text(localized("No matching settings")).foregroundStyle(.secondary).padding(8)
                    }
                }
                .padding(.horizontal, 6)
            }
            Text(verbatim: AppMetadata.current.title)
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(15)
        }
    }

    private func choose(_ page: SettingsPage) {
        focused = false
        navigation.select(page)
    }

    private func pageButton(_ page: SettingsPage) -> some View {
        let selected = page == navigation.page
        return Button {
            choose(page)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: page.symbol).font(.system(size: 14))
                    .foregroundStyle(selected ? .white : Color.accentColor).frame(width: 18)
                Text(page.title).font(.system(size: 13.5)).foregroundStyle(
                    selected ? .white : Color.primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7).frame(height: 29)
            .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
