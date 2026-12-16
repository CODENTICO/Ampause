"""Check the material distributed with Ampause. Keep diagnostics free of matched values."""

import argparse
import plistlib
import re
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
    "Info.plist", "Resources/AppIcon.icns", "Resources/LICENSE.txt",
    "Resources/en.lproj/Localizable.strings", "Resources/ru.lproj/Localizable.strings",
}
PRIVATE_PATH = re.compile(
    rb"(?i)(?:/(?:Users|home)/[^/\s]+/|/(?:private/)?var/folders/|[A-Z]:[\\/]+Users[\\/]|"
    rb"file://(?:localhost)?/|~/[a-zA-Z0-9._-]+/)"
)
# Values are excluded from error output even when a check fails on a public runner.
PRIVATE_DATA = re.compile(
    rb"-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----|"
    rb"https?://[^/\s:@]+:[^/\s@]+@|"
    rb"(?i:\b(?:password|api[_-]?key|client[_-]?secret|access[_-]?token)\s*[:=]\s*['\"][^'\"]{8,}['\"])"
)
IMPORTS = re.compile(r"(?m)^\s*(?:@\w+\s+|(?:public|private|internal|package)\s+)*import\s+(\w+)")
ALLOWED_IMPORTS = {
    "Sources/PowerKit": {"Foundation"},
    "Sources/PowerSystem": {"Darwin", "Foundation", "IOKit", "PowerKit", "SMCBridge"},
    "Sources/PowerControl": {"Foundation", "PowerKit", "PowerSystem"},
    "Sources/Ampause/Application": {"AppKit", "PowerKit"},
    "Sources/Ampause/Services": {
        "AppKit", "Foundation", "IOKit", "PowerKit", "PowerSystem", "Security", "ServiceManagement",
    },
    "Sources/Ampause/Presentation": {"AppKit", "Foundation", "PowerKit", "SwiftUI"},
    "Sources/Ampause/Views": {"AppKit", "SwiftUI"},
    "Sources/Ampause/Views/Widgets": {"SwiftUI"},
    "Sources/Ampause/ViewModels": {"Foundation", "Observation", "PowerKit", "ServiceManagement"},
}


def check_data(name, data):
    if PRIVATE_PATH.search(data) or str(ROOT).encode() + b"/" in data:
        raise SystemExit(f"{name}: machine-specific path")
    if PRIVATE_DATA.search(data):
        raise SystemExit(f"{name}: possible credential")


def check_code(path, text):
    name = path.as_posix()
    for prefix, allowed in ALLOWED_IMPORTS.items():
        if name.startswith(prefix + "/") and set(IMPORTS.findall(text)) - allowed:
            raise SystemExit(f"{name}: unexpected module dependency")
    # Localized test strings and string tables may contain non-English text.
    if path.suffix in {".swift", ".c", ".h", ".strings"}:
        comments = re.findall(r'//[^\n]*|/\*.*?\*/', text, re.S)
    elif path.suffix in {".sh", ".py", ".yml"}:
        comments = re.findall(r"(?m)^\s*#.*$", text)
    else:
        return
    if any(re.search(r"[^\W\d_a-zA-Z]", comment) for comment in comments):
        raise SystemExit(f"{name}: use English in code comments")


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
    for path in sorted(files):
        item = ROOT / path
        if item.is_symlink() or not item.is_file():
            raise SystemExit(f"Missing or invalid source file: {path}")
        data = item.read_bytes()
        check_data(path, data)
        if path.suffix != ".png":
            check_code(path, data.decode("utf-8"))
        yield path, data


def check_bundle(contents):
    items = list(contents.rglob("*"))
    if any(p.is_symlink() for p in items):
        raise SystemExit("Unexpected link inside app bundle")
    files = {p.relative_to(contents).as_posix() for p in items if p.is_file()}
    if files != BUNDLE_FILES:
        raise SystemExit("Unexpected or missing app bundle files")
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
