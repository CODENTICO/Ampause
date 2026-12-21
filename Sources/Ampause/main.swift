import AppKit

let option = CommandLine.arguments.dropFirst().first
if option == "--relaunch-after-update" {
    do { try UpdateInstaller.relaunch() } catch { exit(1) }
} else if option == "--verify-bundle" {
    let metadata = AppMetadata.current
    guard metadata.isRunningBundle, let version = metadata.version, metadata.updatePublicKey?.count == 32,
        !AppResources.license.isEmpty,
        VersionEntry.parse(AppResources.history, language: interfaceLanguage).first?.id == version.number
    else {
        print("Invalid Ampause bundle metadata or resources.")
        exit(1)
    }
    do { _ = try PowerHelper.verifiedLaunch() } catch {
        print(UserNotice(error).message)
        exit(1)
    }
} else if option == "--status" {
    if MacFamily.current == .desktop {
        print(MacFamily.desktopMessage)
        exit(1)
    }
    do { try diagnose() } catch {
        print(UserNotice(error).message)
        exit(1)
    }
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    app.run()
}
