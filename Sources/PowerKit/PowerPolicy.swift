package enum PowerPolicy {
    package static let adapterRecoveryLevel = 20
    package static let limitRange = 10...100
    package static let noLimit = limitRange.upperBound
    package static let restartGap = 2
    package static let batteryHourSeconds = 3_600.0
}
