import Foundation
import Security

enum PowerHelper {
    enum Failure: Error { case invalidBundle }

    // Validate the sealed bundle and its nested helper before prompting for privileges.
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
