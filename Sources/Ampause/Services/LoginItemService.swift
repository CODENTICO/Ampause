import AppKit
import ServiceManagement

@MainActor
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

enum LoginLaunch {
    // Avoid registering a temporary copy launched from a read-only disk image.
    static func canRegister(_ bundle: URL) -> Bool {
        guard bundle.pathExtension == "app" else { return false }
        let volume = try? bundle.resourceValues(forKeys: [.volumeIsReadOnlyKey])
        return volume?.volumeIsReadOnly == false
    }

    // The launch event is only available during applicationDidFinishLaunching.
    // Registration alone doesn't distinguish a login from a manual launch.
    static func isAutomatic(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication || event.eventID == kAEReopenApplication else {
            return false
        }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
            || event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem)?.booleanValue == true
    }
}
