import Foundation
import IOKit

enum MacFamily: Equatable {
    case notebook, desktop, unknown

    static let desktopMessage = localized("Ampause is designed for MacBook")

    init(productName: String) {
        let name = productName.lowercased().filter { !$0.isWhitespace }
        if name.hasPrefix("macbook") {
            self = .notebook
        } else if ["macmini", "macstudio", "macpro", "imac"].contains(where: name.hasPrefix) {
            self = .desktop
        } else {
            self = .unknown
        }
    }

    // Modern model IDs such as Mac16,8 don't encode the form factor.
    // Only a positively identified desktop should exit on launch.
    static let current: MacFamily = {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        if entry != 0 {
            defer { IOObjectRelease(entry) }
            for key in ["product-name", "product-description"] {
                let raw = IORegistryEntryCreateCFProperty(entry, key as CFString, nil, 0)?.takeRetainedValue()
                let name: String
                if let data = raw as? Data {
                    name = String(decoding: data.prefix(while: { $0 != 0 }), as: UTF8.self)
                } else if let value = raw as? String {
                    name = value
                } else {
                    continue
                }
                let family = MacFamily(productName: name)
                if family != .unknown { return family }
            }
        }
        guard let data = SystemReport.read("SPHardwareDataType"),
            let report = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let devices = report["SPHardwareDataType"] as? [[String: Any]],
            let name = devices.first?["machine_name"] as? String
        else { return .unknown }
        return MacFamily(productName: name)
    }()
}
