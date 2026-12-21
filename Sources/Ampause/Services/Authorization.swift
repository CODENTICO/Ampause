import Foundation
import PowerKit

enum Authorization {
    // Check the private copy after the authorization dialog. Paths and session
    // arguments are positional parameters and never part of the shell source.
    static let stageAndRun = #"""
        set -eu
        umask 077
        cd /
        test -f "$1" && test ! -L "$1" || exit 74
        dir=$(/usr/bin/mktemp -d /private/tmp/ampause.XXXXXXXX)
        tool="$dir/PowerControl"
        cleanup() {
            /bin/rm -f "$tool"
            /bin/rmdir "$dir"
        }
        trap cleanup EXIT
        /bin/dd if="$1" of="$tool" bs=65536 count=65 2>/dev/null
        actual=$(/usr/bin/shasum -a 256 "$tool" | /usr/bin/cut -d ' ' -f 1)
        test "$actual" = "$2" || exit 74
        /bin/chmod 500 "$tool"
        /usr/bin/codesign --verify --strict "$tool" || exit 74
        "$tool" "$3" "$4" "$5"
        """#

    static let script = """
        on run argv
            set cmd to "/usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/sh -c " & quoted form of (item 1 of argv) & " ampause"
            repeat with i from 2 to 6
                set cmd to cmd & " " & quoted form of (item i of argv)
            end repeat
            do shell script cmd & " </dev/null >/dev/null 2>&1 &" with prompt (item 7 of argv) with administrator privileges
        end run
        """

    static func launchHelper(token: UUID) throws {
        let helper = try PowerHelper.verifiedLaunch()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        let prompt = localized("Allow Ampause to manage power until you quit the app.")
        process.arguments = [
            "-e", script, stageAndRun, helper.url.path, helper.digest, token.uuidString,
            String(getuid()), String(getpid()), prompt,
        ]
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
