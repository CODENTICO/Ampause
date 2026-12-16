# Building Ampause

Use an Apple silicon Mac running macOS 15 or later with Xcode 26.3 and Python 3. Run the commands from the project root.

## Test and run

Quit any running copy of Ampause before opening a local build.

```sh
./Scripts/check.sh
./build.sh
open ./Ampause.app
```

[check.sh](../Scripts/check.sh) checks formatting, localizations, module boundaries, publication files and documentation before running the Swift tests. The tests use simulated power hardware.

[build.sh](../build.sh) packages the app with its privileged helper, localizations and icon. It signs the helper and app ad hoc and verifies the bundle. The app can change real power settings after authorization.

To test menu bar positioning and resizing, run `AMPAUSE_TEST_WINDOW=1 swift test` in a desktop session. This test briefly displays a panel.

## Package a DMG

For a new version, increment `CFBundleVersion` and set `CFBundleShortVersionString` in [Info.plist](../Resources/Info.plist) to the new three-part version. Keep one matching `## vX.Y.Z` heading in [CHANGELOG.md](../CHANGELOG.md). The release notes use the Russian section first, followed by English.

```sh
./Scripts/release.sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
(cd dist && shasum -a 256 -c "Ampause-$version-arm64.dmg.sha256")
```

The [packaging script](../Scripts/release.sh) creates an arm64 DMG, its SHA-256 checksum and release notes in `dist/`. The DMG is unsigned. The app has no Apple notarization.

To verify a packaged app and its helper without administrator access, run `./Ampause.app/Contents/MacOS/Ampause --verify-bundle` from the directory containing the app. A successful check exits silently.

The [release workflow](../.github/workflows/release.yml) publishes the DMG and checksum after checks pass on a new tag matching `v` followed by the app version. Use the checksum from the same release as the downloaded DMG.

## Panel screenshots

Run the panel tests in English and Russian. The tests save simulated readings in `.build/` for the active language. Use the default panel with Automatic energy mode and a neutral battery indicator. Strip EXIF metadata from each PNG before publication.

```sh
xcrun pngcrush -q -rem eXIf .build/en-default.png Docs/PanelEN.png
xcrun pngcrush -q -rem eXIf .build/en-default-dark.png Docs/PanelDarkEN.png
xcrun pngcrush -q -rem eXIf .build/ru-default.png Docs/Panel.png
xcrun pngcrush -q -rem eXIf .build/ru-default-dark.png Docs/PanelDark.png
python3 Scripts/check_public.py
```

## Source archive

Run `python3 Scripts/check_public.py --zip` to validate the project files and create a source archive in `dist/`. It excludes Git metadata, local settings and build products.

[Architecture](Architecture.md)
