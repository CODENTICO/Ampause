import CryptoKit
import Foundation

enum UpdateError: Error { case invalidSignature, invalidUpdate, installLocation, installation }

struct AppRelease: Equatable, Sendable {
    let version: AppVersion
    let notes: String
    let digest: Data

    static func imageURL(_ version: AppVersion) -> URL {
        let base = "https://github.com/CODENTICO/Ampause/releases/download"
        return URL(string: "\(base)/v\(version.number)/Ampause-\(version.number)-arm64.dmg")!
    }

    static func newerVersion(in data: Data, than installed: AppVersion) throws -> AppVersion? {
        struct Response: Decodable {
            let tagName: String
            let draft: Bool
            let prerelease: Bool
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(Response.self, from: data)
        guard !response.draft, !response.prerelease, response.tagName.first == "v",
            let version = AppVersion(String(response.tagName.dropFirst()))
        else { throw UpdateError.invalidUpdate }
        return version > installed ? version : nil
    }

    static func verified(_ data: Data, expected: AppVersion, publicKey: Data) throws -> Self {
        struct Envelope: Decodable {
            let payload: Data
            let signature: Data
        }
        struct Manifest: Decodable {
            let version: String
            let digest: Data
            let notes: String
        }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: publicKey)
        guard key.isValidSignature(envelope.signature, for: envelope.payload) else {
            throw UpdateError.invalidSignature
        }
        let manifest = try JSONDecoder().decode(Manifest.self, from: envelope.payload)
        guard manifest.version == expected.number, manifest.digest.count == SHA256.byteCount,
            !manifest.notes.isEmpty
        else { throw UpdateError.invalidUpdate }
        return Self(version: expected, notes: manifest.notes, digest: manifest.digest)
    }

    func verifyImage(_ data: Data) throws {
        guard Data(SHA256.hash(data: data)) == digest else { throw UpdateError.invalidSignature }
    }

    static func latest() async throws -> Self? {
        let app = AppMetadata.current
        guard app.isRunningBundle, let installed = app.version, let key = app.updatePublicKey
        else { throw UpdateError.invalidUpdate }
        let url = URL(string: "https://api.github.com/repos/CODENTICO/Ampause/releases/latest")!
        let data = try await fetch(url, limit: 1_000_000)
        guard let version = try newerVersion(in: data, than: installed) else { return nil }
        let manifest = try await fetch(imageURL(version).appendingPathExtension("update.json"), limit: 512_000)
        return try verified(manifest, expected: version, publicKey: key)
    }

    func download() async throws -> Data {
        let data = try await Self.fetch(Self.imageURL(version), limit: 32_000_000)
        try Task.checkCancellation()
        return data
    }

    private static func fetch(_ url: URL, limit: Int) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue("Ampause", forHTTPHeaderField: "User-Agent")
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 90
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
            http.url?.scheme == "https", response.expectedContentLength <= limit
        else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return data
    }
}
