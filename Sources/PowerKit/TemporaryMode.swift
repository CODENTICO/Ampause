import Foundation

package enum TemporaryMode: Equatable, Sendable {
    case battery(until: Date?)
    case topUp(original: LimitRegisters)

    var endCommand: Command {
        switch self {
        case .battery: .mains
        case .topUp: .cancelFull
        }
    }
}
