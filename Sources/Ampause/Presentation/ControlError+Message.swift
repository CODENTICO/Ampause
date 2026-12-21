import Foundation
import PowerKit

/// Retain only the reason. Resolve its text in the current interface language.
enum UserNotice {
    case control(ControlError)
    case invalidBundle, login, other

    init(_ error: Error) {
        switch error {
        case let reason as ControlError: self = .control(reason)
        case is PowerHelper.Failure: self = .invalidBundle
        default: self = .other
        }
    }

    var message: String {
        switch self {
        case .control(let reason): reason.message
        case .invalidBundle:
            localized("Ampause couldn’t verify the app or its helper. Reinstall Ampause from a trusted source.")
        case .login: localized("Couldn’t change the login setting. Check Login Items in System Settings.")
        case .other: localized("The operation failed. Try again.")
        }
    }
}

extension ControlError {
    var message: String {
        switch self {
        case .batteryMissing: localized("No battery detected.")
        case .batteryData: localized("Battery data is unavailable.")
        case .modeUnsupported: localized("This energy mode is unavailable for the selected power source.")
        case .modeUnconfirmed: localized("Couldn’t confirm the energy mode. Check System Settings.")
        case .unavailable: localized("The power controller is unavailable.")
        case .unsupported: localized("This firmware doesn’t support charge control.")
        case .refused: localized("The controller rejected the change. Check firmware compatibility.")
        case .batteryUnconfirmed: localized("Couldn’t confirm the switch to battery power. The adapter was re-enabled.")
        case .verification: localized("The controller didn’t confirm the new settings. The change was canceled.")
        case .rollback: localized("Couldn’t restore the settings. Check the power source and charge limit.")
        case .inactive: localized("Connect the adapter and check the power source.")
        case .low: localized("The battery must be above \(PowerPolicy.adapterRecoveryLevel)% to turn off the adapter.")
        case .invalid: localized("This command is unavailable in the current mode.")
        case .limitChanged: localized("The charge limit changed outside Ampause. Check the current limit.")
        case .connection: localized("Lost connection to the helper. Check the power source and try again.")
        case .cancelled: localized("Authorization was canceled. No settings were changed.")
        }
    }
}
