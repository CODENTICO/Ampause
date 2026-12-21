import Foundation
import PowerKit

func userMessage(for error: Error) -> String {
    if let reason = error as? ControlError { return reason.message }
    if error is PowerHelper.Failure {
        return localized("Ampause couldn’t verify the app or its helper. Reinstall Ampause from a trusted source.")
    }
    return localized("The operation failed. Try again.")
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
        case .low: localized("The battery must be above 20% to turn off the adapter.")
        case .invalid: localized("This command is unavailable in the current mode.")
        case .limitChanged: localized("The charge limit changed outside Ampause. Check the current limit.")
        case .connection: localized("Lost connection to the helper. Check the power source and try again.")
        case .cancelled: localized("Authorization was canceled. No settings were changed.")
        }
    }
}
