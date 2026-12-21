import CryptoKit
import Foundation
import Testing

@testable import Ampause

// Exercise the exact staging script as the current user, using a small
// ad hoc signed fixture. No AppleScript execution, helper launch or hardware access.
@Test func verifyHelperBeforeAndAfterAuthorization() throws {
    let files = FileManager.default
    let dir = files.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    try files.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: dir) }
    let file = dir.appendingPathComponent("User's copy of echo")
    func run(_ binary: String, _ arguments: [String]) throws {
        let process = Process()
        process.currentDirectoryURL = dir
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }

    let source = dir.appendingPathComponent("echo.c")
    try """
    #include <stdio.h>
    int main(int argc, char **argv) {
        if (argc != 4) return 1;
        printf("%s %s %s\\n", argv[1], argv[2], argv[3]);
        return 0;
    }
    """.write(to: source, atomically: true, encoding: .utf8)
    try run("/usr/bin/cc", [source.path, "-o", file.path])
    try run("/usr/bin/codesign", ["--force", "--sign", "-", "--options", "runtime", file.lastPathComponent])
    try run("/usr/bin/osacompile", ["-o", dir.appendingPathComponent("launch.scpt").path, "-e", Authorization.script])
    let contents = try Data(contentsOf: file)
    let digest = SHA256.hash(data: contents).map { String(format: "%02x", $0) }.joined()
    let launch = try PowerHelper.verifyExecutable(file, expected: digest)

    func stage(_ url: URL, status: Int32, output: String = "") throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "-i", "PATH=/usr/bin:/bin:/usr/sbin:/sbin", "/bin/sh", "-c", Authorization.stageAndRun, "ampause",
            url.path, launch.digest, "test token", "501", "1234",
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == status)
        #expect(String(decoding: bytes, as: UTF8.self) == output)
    }

    try stage(launch.url, status: 0, output: "test token 501 1234\n")
    let link = dir.appendingPathComponent("link")
    try files.createSymbolicLink(at: link, withDestinationURL: file)
    #expect(throws: PowerHelper.Failure.self) { try PowerHelper.verifyExecutable(link, expected: digest) }
    try stage(link, status: 74)
    try files.removeItem(at: file)
    try files.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: file)
    #expect(throws: PowerHelper.Failure.self) { try PowerHelper.verifyExecutable(file, expected: digest) }
    try stage(launch.url, status: 74)
}
