import AppKit

let option = CommandLine.arguments.dropFirst().first
if option == "--verify-bundle" {
    do { _ = try PowerHelper.verifiedURL() } catch {
        print(userMessage(for: error))
        exit(1)
    }
} else if option == "--status" {
    if MacFamily.current == .desktop {
        print(MacFamily.desktopMessage)
        exit(1)
    }
    do { try diagnose() } catch {
        print(userMessage(for: error))
        exit(1)
    }
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    app.run()
}
