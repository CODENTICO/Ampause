import Foundation
import Testing

@testable import Ampause

// The release job supplies a real signed manifest and DMG. Exercise replacement on
// a disposable installation without running the downloaded code or touching power.
@Test(.enabled(if: ProcessInfo.processInfo.environment["AMPAUSE_TEST_UPDATE"] == "1"))
func packagedUpdateRoundTrip() throws {
    let files = FileManager.default
    let root = URL(fileURLWithPath: files.currentDirectoryPath)
    let version = try #require(AppMetadata.current.version)
    let key = try #require(AppMetadata.current.updatePublicKey)
    let dist = root.appendingPathComponent("dist")
    let image = dist.appendingPathComponent(AppRelease.imageURL(version).lastPathComponent)
    let signed = try Data(contentsOf: image.appendingPathExtension("update.json"))
    let release = try AppRelease.verified(signed, expected: version, publicKey: key)
    let notes = try String(contentsOf: dist.appendingPathComponent("notes.md"), encoding: .utf8)
    #expect(release.notes == notes)
    let temp = root.appendingPathComponent(".build").appendingPathComponent(UUID().uuidString)
    let app = temp.appendingPathComponent("Ampause.app")
    try files.createDirectory(at: temp, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: temp) }
    try files.createDirectory(at: app, withIntermediateDirectories: false)
    let marker = app.appendingPathComponent("original")
    try Data().write(to: marker)
    let update = try UpdateInstaller.stage(Data(contentsOf: image), release: release, beside: app)
    try update.swap()
    #expect(!files.fileExists(atPath: marker.path))
    _ = try PowerHelper.verifiedURL(in: app)
    try update.swap()
    #expect(files.fileExists(atPath: marker.path))
    update.discard()
}
