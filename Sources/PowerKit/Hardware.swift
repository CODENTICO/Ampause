package enum Register: CaseIterable {
    case active, upper, lower, adapter
}

package protocol Hardware {
    func read(_ field: Register) throws -> Int
    func write(_ value: Int, to field: Register) throws
    func battery() throws -> Battery
    func firmwareCharge() -> Int?
}

extension Hardware {
    package func firmwareCharge() -> Int? { nil }
}
