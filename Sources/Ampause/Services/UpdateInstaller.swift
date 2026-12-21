import Foundation

// Only a user-writable installation can be updated. Never ask the privileged power helper
// to download, mount, replace or launch application code.
struct UpdateInstaller: Sendable {
    let destination: URL
    let staged: URL
    let version: AppVersion

    private static let stagingPrefix = ".ampause-update-"

    static func canReplace(_ app: URL) -> Bool {
        let files = FileManager.default
        let directories = [
            URL(fileURLWithPath: "/Applications"),
            files.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
        ]
        return directories.contains { $0.appendingPathComponent("Ampause.app").path == app.path }
            && app.resolvingSymlinksInPath().path == app.path
            && files.isWritableFile(atPath: app.deletingLastPathComponent().path)
            && files.isWritableFile(atPath: app.path)
    }

    static func prepare(_ release: AppRelease) async throws -> Self {
        let current = Bundle.main.bundleURL
        guard canReplace(current) else { throw UpdateError.installLocation }
        guard let installed = AppMetadata.current.version, release.version > installed else {
            throw UpdateError.invalidUpdate
        }
        let data = try await release.download()
        return try await Task.detached(priority: .utility) {
            try stage(data, release: release, beside: current)
        }.value
    }

    static func stage(_ data: Data, release: AppRelease, beside app: URL) throws -> Self {
        try release.verifyImage(data)
        let fm = FileManager.default
        let folder = app.deletingLastPathComponent().appendingPathComponent(stagingPrefix + UUID().uuidString)
        let mount = folder.appendingPathComponent("disk")
        let image = folder.appendingPathComponent("update.dmg")
        let staged = folder.appendingPathComponent("Ampause.app")
        try fm.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var keep = false
        var mounted = false
        defer {
            if !keep && !mounted { try? fm.removeItem(at: folder) }
        }
        try data.write(to: image, options: .withoutOverwriting)
        try fm.createDirectory(at: mount, withIntermediateDirectories: false)
        try run(
            "/usr/bin/hdiutil",
            ["attach", image.path, "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path])
        mounted = true
        do {
            try fm.copyItem(at: mount.appendingPathComponent("Ampause.app"), to: staged)
        } catch {
            if (try? run("/usr/bin/hdiutil", ["detach", mount.path])) != nil { mounted = false }
            throw error
        }
        try run("/usr/bin/hdiutil", ["detach", mount.path])
        mounted = false
        _ = rmdir(mount.path)
        try fm.removeItem(at: image)
        let update = Self(destination: app, staged: staged, version: release.version)
        try update.validate()
        keep = true
        return update
    }

    private func validate() throws {
        let app = AppMetadata.current
        let candidate = try AppMetadata(plist: staged.appendingPathComponent("Contents/Info.plist"))
        guard staged.resolvingSymlinksInPath().path == staged.path,
            let identifier = app.identifier, candidate.identifier == identifier,
            let executable = app.executable, candidate.executable == executable,
            candidate.version == version,
            let minimum = candidate.minimumSystemVersion, !minimum.isEmpty
        else { throw UpdateError.invalidUpdate }
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let os = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
        guard os.compare(minimum, options: .numeric) != .orderedAscending else { throw UpdateError.invalidUpdate }
        _ = try PowerHelper.verifiedURL(in: staged)
    }

    func discard() {
        try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
    }

    // Both bundles are on the same volume. The old bundle becomes the rollback copy.
    func swap() throws {
        guard renamex_np(destination.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
            throw UpdateError.installation
        }
    }

    func install() throws {
        var swapped = false
        defer { if !swapped { discard() } }
        guard Self.canReplace(destination), destination == Bundle.main.bundleURL else {
            throw UpdateError.installLocation
        }
        try validate()
        try swap()
        swapped = true
        do {
            // Start the old, already trusted executable only. Launch Services opens the update.
            let launcher = Process()
            launcher.executableURL = staged.appendingPathComponent("Contents/MacOS/Ampause")
            launcher.arguments = ["--relaunch-after-update", String(ProcessInfo.processInfo.processIdentifier)]
            try launcher.run()
        } catch {
            try swap()
            swapped = false
            throw error
        }
    }

    static func relaunch() throws {
        let original = Bundle.main.bundleURL
        let folder = original.deletingLastPathComponent()
        let current = folder.deletingLastPathComponent().appendingPathComponent("Ampause.app")
        guard original.lastPathComponent == "Ampause.app", folder.lastPathComponent.hasPrefix(stagingPrefix),
            UUID(uuidString: String(folder.lastPathComponent.dropFirst(stagingPrefix.count))) != nil,
            original.resolvingSymlinksInPath().path == original.path, canReplace(current),
            let old = AppMetadata.current.version, let pid = Int32(CommandLine.arguments.last ?? ""), pid > 1
        else { throw UpdateError.installLocation }
        for _ in 0..<300 {
            if kill(pid, 0) != 0 { break }
            Thread.sleep(forTimeInterval: 0.1)
        }
        guard kill(pid, 0) != 0 else { throw UpdateError.installation }
        let backup = Self(destination: current, staged: original, version: old)
        do {
            try run("/usr/bin/open", [current.path])
        } catch {
            try backup.swap()
            try run("/usr/bin/open", [current.path, "--args", "--update-failed"])
        }
        try? FileManager.default.removeItem(at: original)
        _ = rmdir(folder.path)
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateError.installation }
    }
}
