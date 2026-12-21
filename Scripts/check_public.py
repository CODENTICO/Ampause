"""Check the material distributed with Ampause. Keep diagnostics free of matched values."""

import argparse
import os
import plistlib
import re
import subprocess
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ROOT_FILES = {
    ".gitignore", ".swift-format", "Package.swift", "build.sh", "LICENSE",
    "README.md", "README.ru.md", "CONTRIBUTING.md", "CHANGELOG.md", "SECURITY.md",
}
SOURCE_TYPES = {
    ".github": {".yml", ".md"},
    "Docs": {".md", ".png"},
    "Resources": {".plist"},
    "Scripts": {".swift", ".sh", ".py"},
    "Sources": {".swift", ".strings", ".c", ".h"},
    "Tests": {".swift"},
}
BUNDLE_FILES = {
    "MacOS/Ampause", "Helpers/PowerControl", "_CodeSignature/CodeResources",
    "Info.plist", "Resources/AppIcon.icns", "Resources/LICENSE.txt", "Resources/CHANGELOG.md",
    "Resources/en.lproj/Localizable.strings", "Resources/ru.lproj/Localizable.strings",
}
PRIVATE_PATH = re.compile(
    rb"(?i)(?:/(?:Users|home)/[^/\s]+/|/(?:private/)?var/folders/|[A-Z]:[\\/]+Users[\\/]|"
    rb"file://(?:localhost)?/|~/[a-zA-Z0-9._-]+/)"
)
# Values are excluded from error output even when a check fails on a public runner.
PRIVATE_DATA = re.compile(
    rb"-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----|"
    rb"\b(?:ssh-(?:rsa|ed25519)|ecdsa-sha2-\S+)\s+AAAA[A-Za-z0-9+/]{20,}|"
    rb"\b(?:github_pat_|gh[opsur]_)[A-Za-z0-9_]{28,}|"
    rb"\b(?:http|https|ssh)://[^/\s:@]+:[^/\s@]+@|"
    rb"(?i:\b(?:password|api[_-]?key|client[_-]?secret|access[_-]?token)\s*[:=]\s*['\"][^'\"]{8,}['\"])"
)
EMAIL = re.compile(rb"(?i)[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}\b")
PNG_CHUNKS = {b"IHDR", b"PLTE", b"IDAT", b"IEND", b"tRNS", b"sRGB", b"gAMA", b"cHRM"}
IMPORTS = re.compile(r"(?m)^\s*(?:@\w+\s+|(?:public|private|internal|package)\s+)*import\s+(\w+)")
ALLOWED_IMPORTS = {
    "Sources/PowerKit": {"Foundation"},
    "Sources/PowerSystem": {"Darwin", "Foundation", "IOKit", "PowerKit", "SMCBridge"},
    "Sources/PowerControl": {"Foundation", "PowerKit", "PowerSystem"},
    "Sources/Ampause/Application": {"AppKit", "PowerKit"},
    "Sources/Ampause/Services": {
        "AppKit", "CryptoKit", "Foundation", "IOKit", "MachO", "PowerKit", "PowerSystem", "Security", "ServiceManagement",
    },
    "Sources/Ampause/Presentation": {"AppKit", "Foundation", "PowerKit", "SwiftUI"},
    "Sources/Ampause/Views": {"AppKit", "SwiftUI"},
    "Sources/Ampause/Views/Widgets": {"SwiftUI"},
    "Sources/Ampause/ViewModels": {"Foundation", "Observation", "PowerKit", "ServiceManagement"},
}
FILE_IMPORTS = {
    "Sources/Ampause/Services/BatteryHistoryStore.swift": {"SQLite3"},
    "Sources/Ampause/Views/StatisticsChart.swift": {"Charts"},
}


def check_data(name, data):
    if PRIVATE_PATH.search(data) or str(ROOT).encode() + b"/" in data:
        raise SystemExit(f"{name}: machine-specific path")
    if PRIVATE_DATA.search(data):
        raise SystemExit(f"{name}: possible key or credential")
    if EMAIL.search(data):
        raise SystemExit(f"{name}: possible email address")


def check_png(path, data):
    # Allow image data and standard color information only. Display profiles
    # and compressed metadata can contain identifiers invisible to text scans.
    offset = 8
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        while offset + 12 <= len(data):
            size = int.from_bytes(data[offset:offset + 4], "big")
            kind = data[offset + 4:offset + 8]
            if kind not in PNG_CHUNKS:
                raise SystemExit(f"{path}: unexpected PNG metadata")
            offset += size + 12
            if kind == b"IEND":
                if size == 0 and offset == len(data):
                    return
                break
    raise SystemExit(f"{path}: invalid PNG or trailing data")


def check_architecture(name, text):
    imports = set(IMPORTS.findall(text))
    for prefix, allowed in ALLOWED_IMPORTS.items():
        if name.startswith(prefix + "/") and imports - allowed - FILE_IMPORTS.get(name, set()):
            raise SystemExit(f"{name}: unexpected module dependency")
    if not name.startswith("Sources/") or not name.endswith(".swift"):
        return
    code = re.sub(r"//[^\n]*|/\*.*?\*/", "", text, flags=re.S)
    if name.startswith("Sources/Ampause/"):
        if "PowerSystem" in imports and name not in {
            "Sources/Ampause/Services/PowerReader.swift", "Sources/Ampause/Services/Session.swift",
        }:
            raise SystemExit(f"{name}: use the injected power client")
        if name != "Sources/Ampause/Services/AppMetadata.swift" and re.search(
            r'\b(?:CFBundleShortVersionString|CFBundleVersion|AmpauseUpdatePublicKey)\b', code
        ):
            raise SystemExit(f"{name}: use AppMetadata for bundle metadata")
        if name.startswith(("Sources/Ampause/Views/", "Sources/Ampause/Presentation/")) and re.search(
            r"\b(?:UserDefaults|FileManager|URLSession|PowerClient|PowerInputs|PowerReader|PowerSession|UpdateInstaller)\b",
            code,
        ):
            raise SystemExit(f"{name}: keep I/O and power operations outside presentation")
        if name != "Sources/Ampause/ViewModels/ChargeLimitManager.swift" and re.search(
            r"\.\s*(?:savedLimit|keepLimitOnQuit|dischargeToLimit)\s*=(?!=)", code
        ):
            raise SystemExit(f"{name}: apply limit changes through ChargeLimitManager")
    if name != "Sources/PowerKit/PowerWriter.swift" and re.search(
        r"\.write\s*\([^()\n]*,\s*to:\s*\.(?:adapter|active|upper|lower)\b", code
    ):
        raise SystemExit(f"{name}: use PowerWriter for verified register writes")


def check_code(path, text):
    name = path.as_posix()
    check_architecture(name, text)
    # Localized test strings and string tables may contain non-English text.
    if path.suffix in {".swift", ".c", ".h", ".strings"}:
        comments = re.findall(r'//[^\n]*|/\*.*?\*/', text, re.S)
    elif path.suffix in {".sh", ".py", ".yml"}:
        comments = re.findall(r"(?m)^\s*#.*$", text)
    else:
        return
    if any(re.search(r"[^\W\d_a-zA-Z]", comment) for comment in comments):
        raise SystemExit(f"{name}: use English in code comments")


def git_paths(*options):
    output = subprocess.check_output(["git", "ls-files", "-z", *options], cwd=ROOT)
    return {Path(os.fsdecode(path)) for path in output.split(b"\0") if path}


def source_files():
    files = [Path(name) for name in ROOT_FILES]
    for folder, suffixes in SOURCE_TYPES.items():
        base = ROOT / folder
        if not base.is_dir() or base.is_symlink():
            raise SystemExit(f"Invalid source directory: {folder}")
        for item in base.rglob("*"):
            if item.is_symlink():
                raise SystemExit("Unexpected symbolic link in source tree")
            if item.is_dir() or item.name == ".DS_Store":
                continue
            path = item.relative_to(ROOT)
            if item.suffix not in suffixes or any(p.startswith(".") for p in path.parts[1:]):
                raise SystemExit(f"{folder}: unexpected source file type or hidden file")
            files.append(path)
    if (ROOT / ".git").exists():
        # The archive uses the working tree, including deletions awaiting staging.
        if git_paths() - git_paths("--deleted") - set(files):
            raise SystemExit("Tracked files outside the publication list")
    for path in sorted(files):
        check_data("Source filename", os.fsencode(path))
        item = ROOT / path
        if item.is_symlink() or not item.is_file():
            raise SystemExit(f"Missing or invalid source file: {path}")
        data = item.read_bytes()
        check_data(path, data)
        if path.suffix == ".png":
            check_png(path, data)
        else:
            check_code(path, data.decode("utf-8"))
        yield path, data


def check_bundle(contents):
    items = list(contents.rglob("*"))
    if any(p.is_symlink() for p in items):
        raise SystemExit("Unexpected link inside app bundle")
    files = {p.relative_to(contents).as_posix() for p in items if p.is_file()}
    if files != BUNDLE_FILES:
        raise SystemExit("Unexpected or missing app bundle files")
    if (contents / "Info.plist").read_bytes() != (ROOT / "Resources/Info.plist").read_bytes():
        raise SystemExit("Packaged app metadata differs from Resources/Info.plist")
    for name in files:
        check_data(name, (contents / name).read_bytes())


def write_zip(files):
    version = plistlib.loads(files[Path("Resources/Info.plist")])["CFBundleShortVersionString"]
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Invalid version")
    output = ROOT / "dist" / f"Ampause-{version}-source.zip"
    output.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(output, "w") as archive:
        for path, data in files.items():
            entry = zipfile.ZipInfo("Ampause/" + path.as_posix())
            entry.create_system = 3
            entry.external_attr = (0o100755 if path.suffix == ".sh" else 0o100644) << 16
            archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED)
    print(f"Created {output.name}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--bundle", type=Path)
    mode.add_argument("--zip", action="store_true")
    args = parser.parse_args()
    if args.bundle:
        check_bundle(args.bundle)
    else:
        sources = dict(source_files())
        print(f"Checked {len(sources)} publication files")
        if args.zip:
            write_zip(sources)
