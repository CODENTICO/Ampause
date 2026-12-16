#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Pass an output directory to build a fresh bundle for distribution.
out="${1:-$PWD}"
app="$out/Ampause.app"
contents="$app/Contents"
identifier="$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)"
if [[ -L "$app" || -L "$contents" || -L "$contents/Info.plist" ]] ||
   [[ -e "$app" && "$(plutil -extract CFBundleIdentifier raw "$contents/Info.plist")" != "$identifier" ]]; then
    echo "Refusing to overwrite an unrelated app." >&2
    exit 1
fi

swift build -c release -Xswiftc -DAMPAUSE_APP -Xlinker -dead_strip
bin="$(swift build -c release --show-bin-path)"
# Assemble a new bundle from explicit inputs, never from an old app's contents.
mkdir -p "$out"
work="$(mktemp -d "$out/.ampause-build.XXXXXX")"
trap 'rm -rf "$work"' EXIT
contents="$work/Ampause.app/Contents"
mkdir -p "$contents"/{MacOS,Helpers,Resources} "$work/AppIcon.iconset"
xcrun swiftc -parse-as-library Sources/Ampause/Presentation/AmpauseMark.swift Scripts/Icon.swift -o "$work/icon"
"$work/icon" "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o "$contents/Resources/AppIcon.icns"
cp -X Resources/Info.plist "$contents/Info.plist"
for language in en ru; do
    mkdir -p "$contents/Resources/$language.lproj"
    cp -X "Sources/Ampause/Resources/$language.lproj/Localizable.strings" "$contents/Resources/$language.lproj/"
done
cp -X LICENSE "$contents/Resources/LICENSE.txt"
install -m 755 "$bin/Ampause" "$contents/MacOS/Ampause"
install -m 755 "$bin/PowerControl" "$contents/Helpers/PowerControl"

# Leave SwiftPM's debug maps in the build tree. They include absolute machine paths.
xcrun strip -S "$contents/MacOS/Ampause" "$contents/Helpers/PowerControl"
codesign --force --sign - --options runtime --identifier local.ampause.control "$contents/Helpers/PowerControl"
codesign --force --sign - --options runtime "$work/Ampause.app"
codesign --verify --deep --strict "$work/Ampause.app"
"$contents/MacOS/Ampause" --verify-bundle
python3 Scripts/check_public.py --bundle "$contents"
if [[ -e "$app" ]]; then
    backup="$(mktemp -d .build/previous-app.XXXXXX)"
    mv "$app" "$backup/Ampause.backup"
fi
mv "$work/Ampause.app" "$app"
echo 'Built Ampause.app'
