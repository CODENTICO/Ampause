import Foundation

enum HealthReport {
    static func maximumCapacity(in data: Data) -> Int? {
        guard let report = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let sections = report["SPPowerDataType"] as? [[String: Any]]
        else { return nil }

        for section in sections {
            guard let health = section["sppower_battery_health_info"] as? [String: Any],
                let raw = health["sppower_battery_health_maximum_capacity"]
            else { continue }
            if let value = percentage(raw) { return value }
        }
        return nil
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

    static func read() -> Int? {
        SystemReport.read("SPPowerDataType").flatMap(maximumCapacity(in:))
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
