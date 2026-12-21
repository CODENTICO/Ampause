import CryptoKit
import Darwin
import Foundation

// Run with Swift on macOS. Never print the signing key or pass it as an argument.
enum SigningError: Error { case arguments, keyUnavailable, keyMismatch, invalidRelease, cannotStoreKey }

let keyURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/ampause/update.key")

func generate() throws {
    let key = Curve25519.Signing.PrivateKey()
    try FileManager.default.createDirectory(
        at: keyURL.deletingLastPathComponent(), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
    let fd = open(keyURL.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw SigningError.cannotStoreKey }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    try file.write(contentsOf: key.rawRepresentation.base64EncodedData())
    try file.close()
    print("AmpauseUpdatePublicKey", key.publicKey.rawRepresentation.base64EncodedString())
}

func sign(_ image: String) throws {
    let env = ProcessInfo.processInfo.environment
    let encoded = env["AMPAUSE_UPDATE_SIGNING_KEY"] ?? (try? String(contentsOf: keyURL, encoding: .utf8))
    guard let encoded, let raw = Data(base64Encoded: encoded.trimmingCharacters(in: .whitespacesAndNewlines))
    else { throw SigningError.keyUnavailable }
    let key = try Curve25519.Signing.PrivateKey(rawRepresentation: raw)
    let infoData = try Data(contentsOf: URL(fileURLWithPath: "Resources/Info.plist"))
    guard let info = try PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String: Any],
        info["AmpauseUpdatePublicKey"] as? String == key.publicKey.rawRepresentation.base64EncodedString()
    else { throw SigningError.keyMismatch }
    let url = URL(fileURLWithPath: image)
    let notes = try String(
        contentsOf: url.deletingLastPathComponent().appendingPathComponent("notes.md"), encoding: .utf8)
    guard let version = info["CFBundleShortVersionString"] as? String,
        url.lastPathComponent == "Ampause-\(version)-arm64.dmg", !notes.isEmpty
    else { throw SigningError.invalidRelease }
    let hash = Data(SHA256.hash(data: try Data(contentsOf: url)))
    let payload = try JSONEncoder().encode(["version": version, "digest": hash.base64EncodedString(), "notes": notes])
    let signature = try key.signature(for: payload)
    guard key.publicKey.isValidSignature(signature, for: payload) else { throw SigningError.invalidRelease }
    let manifest = try JSONEncoder().encode(["payload": payload, "signature": signature])
    try manifest.write(to: url.appendingPathExtension("update.json"), options: .atomic)
    print("Signed update for Ampause \(version)")
}

do {
    switch CommandLine.arguments.dropFirst().first {
    case "generate": try generate()
    case "sign" where CommandLine.arguments.count == 3: try sign(CommandLine.arguments[2])
    default: throw SigningError.arguments
    }
} catch {
    print("Update signing failed (\(type(of: error))). Check the signing key, version and release files.")
    exit(1)
}
