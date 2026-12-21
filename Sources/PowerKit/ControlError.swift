package enum ControlError: UInt8, Error, Sendable {
    case unavailable = 1
    case unsupported, refused, verification, rollback, inactive, low, invalid, connection, cancelled
    case batteryMissing, batteryData
    case modeUnsupported, modeUnconfirmed, batteryUnconfirmed
    case limitChanged
}
