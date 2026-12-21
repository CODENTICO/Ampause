import PowerKit

struct SavedLimit: Equatable {
    let target: Thresholds
    // Older versions never captured the actual inactive bounds.
    let original: LimitRegisters?
    let applied: Thresholds

    init(target: Thresholds, original: LimitRegisters?, applied: Thresholds? = nil) {
        self.target = target
        self.original = original
        self.applied = applied ?? target
    }

    var holdAt: Int? { applied == target ? nil : applied.upper }

    func requestedLimit(matching thresholds: Thresholds?) -> Int? {
        applied == thresholds ? target.upper : nil
    }

    init?(record: [String: Int]) {
        guard let percent = record["percent"], let target = try? Thresholds.limit(percent),
            let upper = record["upper"], let lower = record["lower"]
        else { return nil }
        // In 1.8.0 the pair 0/0 with no active field meant "unknown".
        if record["active"] == nil && upper == 0 && lower == 0 {
            self.init(target: target, original: nil)
            return
        }
        guard let original = try? LimitRegisters(active: record["active"] ?? 2, upper: upper, lower: lower),
            let applied = try? target.holding(at: record["holdAt"])
        else { return nil }
        self.init(target: target, original: original, applied: applied)
    }

    var record: [String: Int] {
        var data = ["percent": target.upper, "upper": original?.upper ?? 0, "lower": original?.lower ?? 0]
        data["active"] = original?.active
        data["holdAt"] = holdAt
        return data
    }
}
