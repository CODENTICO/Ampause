"""Verify release metadata and local documentation links without network access."""

import plistlib
import re
from pathlib import Path
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[1]
LINK = re.compile(r'(?:\]\(|(?:href|src)=")([^")]+)')


def check_version():
    info = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
    version = info["CFBundleShortVersionString"]
    if not re.fullmatch(r"\d+\.\d+\.\d+", version) or not info["CFBundleVersion"].isdigit():
        raise SystemExit("Invalid version or build number in Info.plist")
    notes = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    if re.findall(r"^## (.+)$", notes, re.M) != [version]:
        raise SystemExit(f"CHANGELOG.md must contain only the {version} release")
    if re.findall(r"^### (.+)$", notes, re.M) != ["English", "Русский"]:
        raise SystemExit("Release notes must include English and Russian sections")
    for name in ("README.md", "README.ru.md"):
        text = (ROOT / name).read_text(encoding="utf-8")
        versions = re.findall(r"Ampause-([\d.]+)-arm64\.dmg\.sha256", text)
        if versions != [version]:
            raise SystemExit(f"{name} must show the checksum command for {version}")
    return version


def check_links(document):
    count = 0
    for link in LINK.findall(document.read_text(encoding="utf-8")):
        url = urlsplit(link)
        if url.scheme == "https":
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
    files = [*ROOT.glob("*.md"), *(ROOT / "Docs").rglob("*.md"), *(ROOT / ".github").rglob("*.md")]
    total = sum(check_links(path) for path in files)
    print(f"Checked release {version}, {len(files)} documents and {total} local links")
