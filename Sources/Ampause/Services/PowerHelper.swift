import CryptoKit
import Foundation
import MachO
import Security

enum PowerHelper {
    enum Failure: Error { case invalidBundle }

    struct Launch {
        let url: URL
        let digest: String
    }

    // Only the packaged executable has a pin. Never read the expected hash
    // from a mutable file beside the helper when authorizing execution.
    private static var embeddedDigest: String? {
        guard let image = _dyld_get_image_header(0) else { return nil }
        let header = UnsafeRawPointer(image).assumingMemoryBound(to: mach_header_64.self)
        var size: UInt = 0
        guard let bytes = getsectiondata(header, "__TEXT", "__ampause_hash", &size), size == 64 else { return nil }
        return String(bytes: UnsafeBufferPointer(start: bytes, count: Int(size)), encoding: .ascii)
    }

    static func verifiedLaunch() throws -> Launch {
        guard let expected = embeddedDigest else { throw Failure.invalidBundle }
        let url = try verifiedURL()
        return try verifyExecutable(url, expected: expected)
    }

    static func verifyExecutable(_ url: URL, expected: String) throws -> Launch {
        guard url.isFileURL, url.resolvingSymlinksInPath().path == url.path,
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
            values.isRegularFile == true, let size = values.fileSize, (1...4_194_304).contains(size),
            let data = try? Data(contentsOf: url), data.count == size,
            SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == expected
        else { throw Failure.invalidBundle }
        return Launch(url: url, digest: expected)
    }

    // A staged update can have a different helper. Validate the entire seal
    // here and check the running app's own pin only at launch.
    // Ad hoc signatures detect changes to a build, but do not establish publisher identity.
    static func verifiedURL(in bundle: URL = Bundle.main.bundleURL) throws -> URL {
        let root = bundle.resolvingSymlinksInPath()
        let helper = root.appendingPathComponent("Contents/Helpers/PowerControl")
        guard root.pathExtension == "app",
            helper.resolvingSymlinksInPath().path == helper.path,
            FileManager.default.isExecutableFile(atPath: helper.path)
        else { throw Failure.invalidBundle }

        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(root as CFURL, [], &code) == errSecSuccess,
            let code, SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess
        else { throw Failure.invalidBundle }
        return helper
    }
}
