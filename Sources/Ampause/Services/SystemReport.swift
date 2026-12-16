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
            // The localized string can contain a non-breaking space before the percent sign.
            let text = String(describing: raw).filter { !$0.isWhitespace && $0 != "%" }
            if let value = Int(text), (1...100).contains(value) { return value }
        }
        return nil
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
