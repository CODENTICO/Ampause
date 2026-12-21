import Foundation

struct HealthReport: Equatable, Sendable {
    let capacity: Int?
    let cycles: Int?
    let condition: Condition?

    init(capacity: Int?, cycles: Int? = nil, condition: Condition? = nil) {
        self.capacity = capacity
        self.cycles = cycles
        self.condition = condition
    }

    enum Condition: Int, Sendable {
        case normal = 0
        case service = 1
    }

    static func maximumCapacity(in data: Data) -> Int? {
        parse(data)?.capacity
    }

    static func parse(_ data: Data) -> Self? {
        guard let report = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let sections = report["SPPowerDataType"] as? [[String: Any]]
        else { return nil }

        var partial: Self?
        for section in sections {
            guard let health = section["sppower_battery_health_info"] as? [String: Any] else { continue }
            let capacity = health["sppower_battery_health_maximum_capacity"].flatMap(percentage)
            let cycles = (health["sppower_battery_cycle_count"] as? NSNumber).flatMap {
                CFGetTypeID($0) != CFBooleanGetTypeID() && $0.doubleValue >= 0 ? Int(exactly: $0.doubleValue) : nil
            }
            let condition: Condition? =
                switch health["sppower_battery_health"] as? String {
                case "Good", "Normal": .normal
                case "Service Recommended", "Service Battery", "Replace Soon", "Replace Now": .service
                default: nil
                }
            let reading = Self(capacity: capacity, cycles: cycles, condition: condition)
            if capacity != nil { return reading }
            if cycles != nil, partial == nil { partial = reading }
        }
        return partial
    }

    private static func percentage(_ raw: Any) -> Int? {
        if let number = raw as? NSNumber {
            guard CFGetTypeID(number) != CFBooleanGetTypeID(), let value = Int(exactly: number.doubleValue),
                (1...100).contains(value)
            else { return nil }
            return value
        }
        guard let string = raw as? String else { return nil }
        // A localized percent sign can be preceded by a non-breaking space.
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.last == "%" {
            text.removeLast()
            text = text.trimmingCharacters(in: .whitespaces)
        }
        guard text.utf8.allSatisfy({ (48...57).contains($0) }), let value = Int(text),
            (1...100).contains(value)
        else { return nil }
        return value
    }

    static func read() -> Self? {
        SystemReport.read("SPPowerDataType").flatMap(parse)
    }
}

enum SystemReport {
    static func read(_ section: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = [section, "-json", "-timeout", "8"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return data
        } catch { return nil }
    }
}
