import Foundation
import PowerKit

enum Authorization {
    static func launchHelper(token: UUID) throws {
        let path = try PowerHelper.verifiedURL().path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        let script = """
            on run argv
                set cmd to quoted form of (item 1 of argv)
                repeat with i from 2 to 4
                    set cmd to cmd & " " & quoted form of (item i of argv)
                end repeat
                do shell script cmd & " </dev/null >/dev/null 2>&1 &" with prompt (item 5 of argv) with administrator privileges
            end run
            """
        let prompt = localized("Allow Ampause to manage power until you quit the app.")
        process.arguments = ["-e", script, path, token.uuidString, String(getuid()), String(getpid()), prompt]
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        let data = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let message = String(decoding: data, as: UTF8.self)
            throw message.contains("-128") ? ControlError.cancelled : ControlError.connection
        }
    }
}
