"""Verify release metadata and local documentation links without network access."""

import plistlib
import re
from pathlib import Path
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[1]
LINK = re.compile(r'(?:\]\(|(?:href|src|srcset)=")([^")]+)')
RELEASE = "https://github.com/CODENTICO/Ampause/releases/latest"
BUILD_INFO = re.compile(
    r"\.github/workflows|Docs/Building\.md|build\.sh|swift (build|test)|"
    r"xcode|Scripts/|\bCI\b|GitHub Actions|build from source|сборк[аиу]|собрать из исходников",
    re.I,
)


def check_changelog(notes, version):
    releases = re.split(r"^## (.*)$", notes, flags=re.M)
    if len(releases) < 3 or releases[1] != f"v{version}":
        raise SystemExit(f"CHANGELOG.md must start with the v{version} release")
    previous = None
    for tag, body in zip(releases[1::2], releases[2::2]):
        if not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
            raise SystemExit(f"Invalid release heading in CHANGELOG.md: {tag}")
        number = tuple(map(int, tag[1:].split(".")))
        if previous is not None and number >= previous:
            raise SystemExit(f"List releases once, newest first in CHANGELOG.md: {tag}")
        previous = number
        sections = re.split(r"^### (.*)$", body, flags=re.M)
        if sections[1::2] != ["Русский", "English"] or not all(s.strip() for s in sections[2::2]):
            raise SystemExit(f"{tag} needs release notes in Russian first, followed by English")


def check_version():
    info = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
    version = info["CFBundleShortVersionString"]
    parts = version.split(".")
    if (len(parts) != 3 or any(not re.fullmatch(r"0|[1-9][0-9]*", part) or int(part) > 2**63 - 1
                               for part in parts) or not re.fullmatch(r"[0-9]+", info["CFBundleVersion"])):
        raise SystemExit("Invalid version or build number in Info.plist")
    notes = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    check_changelog(notes, version)
    return version


def check_readmes():
    names = {"README.md", "README.ru.md"}
    for name in names:
        text = (ROOT / name).read_text(encoding="utf-8")
        required = (names - {name}) | {RELEASE}
        if not required.issubset(LINK.findall(text)):
            raise SystemExit(f"{name} needs links to the other language and latest release")
        if BUILD_INFO.search(text):
            raise SystemExit(f"{name}: keep build instructions in Docs")


def check_links(document):
    count = 0
    for link in LINK.findall(document.read_text(encoding="utf-8")):
        url = urlsplit(link)
        if url.scheme == "https":
            if url.hostname == "github.com" and len(url.path.strip("/").split("/")) == 1:
                raise SystemExit(f"{document.name}: use a project link instead of a profile")
            continue
        path = (document.parent / unquote(url.path)).resolve() if url.path else document
        if url.scheme or url.netloc or ROOT not in path.parents or not path.exists():
            raise SystemExit(f"Broken local link in {document.name}: {link}")
        if url.fragment:
            headings = re.findall(r"^#+ (.+)$", path.read_text(encoding="utf-8"), re.M)
            anchors = {re.sub(r"[^\w -]", "", h.lower()).replace(" ", "-") for h in headings}
            if unquote(url.fragment) not in anchors:
                raise SystemExit(f"Missing heading for {link} in {document.name}")
        count += 1
    return count


if __name__ == "__main__":
    version = check_version()
    check_readmes()
    files = [*ROOT.glob("*.md"), *(ROOT / "Docs").rglob("*.md"), *(ROOT / ".github").rglob("*.md")]
    total = sum(check_links(path) for path in files)
    print(f"Checked release {version}, {len(files)} documents and {total} local links")
