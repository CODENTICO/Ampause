#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
tag="${1:-v$version}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || "$tag" != "v$version" ]]; then
    echo "Expected v$version from Resources/Info.plist, got $tag" >&2
    exit 1
fi
if [[ "$(uname -m)" != arm64 ]]; then
    echo 'Release builds require an Apple silicon Mac.' >&2
    exit 1
fi

python3 Scripts/check_docs.py
mkdir -p dist .build
work="$(mktemp -d "$PWD/.build/ampause-release.XXXXXX")"
trap 'rm -rf "$work"' EXIT
stage="$work/image"
name="Ampause-$version-arm64.dmg"
awk -v tag="$tag" '
    /^## / { if (found) exit; found = ($2 == tag); next }
    found && (started || NF) { print; started = 1 }
' CHANGELOG.md > "$work/notes.md"
if ! grep -q '[^[:space:]]' "$work/notes.md"; then
    echo "Missing release notes for $version in CHANGELOG.md" >&2
    exit 1
fi

./build.sh "$stage"
contents="$stage/Ampause.app/Contents"
for binary in "$contents/MacOS/Ampause" "$contents/Helpers/PowerControl"; do
    lipo "$binary" -verify_arch arm64
    if LC_ALL=C grep -aFq "$PWD/" "$binary"; then
        echo "Build directory embedded in $binary" >&2
        exit 1
    fi
done
for language in en ru; do
    cmp "Sources/Ampause/Resources/$language.lproj/Localizable.strings" \
        "$contents/Resources/$language.lproj/Localizable.strings"
done
cmp LICENSE "$contents/Resources/LICENSE.txt"
cmp CHANGELOG.md "$contents/Resources/CHANGELOG.md"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname Ampause -srcfolder "$stage" -fs HFS+ -format UDZO "$work/$name"
hdiutil verify -quiet "$work/$name"
(
    cd "$work"
    shasum -a 256 "$name" > "$name.sha256"
    shasum -a 256 -c "$name.sha256"
)
mv "$work/$name" "$work/$name.sha256" "$work/notes.md" dist/
echo "Release files are in dist/."
