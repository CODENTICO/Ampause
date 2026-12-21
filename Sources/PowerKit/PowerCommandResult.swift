/// A successful helper response. Recovery can succeed even when an unrelated
/// register cannot be read. An absent field never confirms a write to that field.
package struct PowerCommandResult: Equatable, Sendable {
    package let registers: LimitRegisters?
    package let adapterEnabled: Bool?
    package let temporary: TemporaryMode?

    package init(registers: LimitRegisters?, adapterEnabled: Bool?, temporary: TemporaryMode?) {
        self.registers = registers
        self.adapterEnabled = adapterEnabled
        self.temporary = temporary
    }

    package static let idle = Self(registers: nil, adapterEnabled: nil, temporary: nil)

    package func verify(_ command: Command) throws {
        switch command {
        case .limit(let percent, let context):
            guard let context else { throw ControlError.invalid }
            let target = try context.target(for: percent)
            if case .topUp(let original) = temporary {
                guard original == target, registers == target.disabled else { throw ControlError.verification }
            } else {
                guard registers == target else { throw ControlError.verification }
            }
        case .fullOnce(let expected):
            guard let expected, temporary == .topUp(original: LimitRegisters(expected)),
                registers == LimitRegisters(expected).disabled
            else { throw ControlError.verification }
        case .battery, .batteryHour:
            guard case .battery(let deadline) = temporary, (deadline != nil) == (command == .batteryHour),
                adapterEnabled == false
            else { throw ControlError.verification }
        case .mains:
            guard adapterEnabled == true else { throw ControlError.verification }
            if case .battery = temporary { throw ControlError.verification }
        case .cancelFull, .finish:
            guard temporary == nil else { throw ControlError.verification }
        }
    }
}
