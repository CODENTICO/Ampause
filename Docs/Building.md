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

Run `./Ampause.app/Contents/MacOS/Ampause --status` for a read-only report. The first line identifies the version of the app being inspected. The SMC line shows the current active flag and both stored thresholds. When `bfF0=0`, charging has no active Ampause limit even if `bfD0` and `bfE0` still hold nonzero values.

During a hold, `Limit` shows the saved selection and `bfD0` shows the temporary ceiling. Compare `FirmwareCharge` with that ceiling. The power line gives the sample timestamp, adapter input and signed battery power in milliwatts. A negative battery value indicates discharge.

To test menu bar positioning and resizing, run `AMPAUSE_TEST_WINDOW=1 swift test` in a desktop session. This test briefly displays a panel.

Run `AMPAUSE_TEST_LANGUAGE=1 swift test --filter switchingLanguagesRelocalizesExistingState` separately. The test switches the test host's language while keeping the same power readings and restores the previous language when finished.

## Package a DMG

For a new version, increment `CFBundleVersion` and set `CFBundleShortVersionString` in [Info.plist](../Resources/Info.plist) to the new three-part version. Add a matching `## vX.Y.Z` section at the top of [CHANGELOG.md](../CHANGELOG.md) and retain earlier entries in descending version order. Describe changes since the previous release under `### Русский` and then `### English`. The packaging script extracts only the section for the current tag.

```sh
./Scripts/release.sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
(cd dist && shasum -a 256 -c "Ampause-$version-arm64.dmg.sha256")
```

The [packaging script](../Scripts/release.sh) creates an LZMA-compressed arm64 DMG (`ULMO`), its SHA-256 checksum and release notes in `dist/`. The DMG is unsigned. The app has no Apple notarization.

The release build uses Swift's `-Osize` and strips local symbols from the packaged app and helper before signing. Keep the matching `.dSYM` files from the build directory separately for crash reports.

To verify a packaged app and its helper without administrator access, run `./Ampause.app/Contents/MacOS/Ampause --verify-bundle` from the directory containing the app. A successful check exits silently.

The [release workflow](../.github/workflows/release.yml) publishes the DMG, checksum and signed update manifest after checks pass on a new tag matching `v` followed by the app version. Use the checksum from the same release as the downloaded DMG.

## Signing updates

The trusted Ed25519 public key is stored under `AmpauseUpdatePublicKey` in the app plist. Keep the corresponding private key outside the repository and back it up securely. The release workflow needs the matching base64-encoded key in the GitHub Actions secret `AMPAUSE_UPDATE_SIGNING_KEY`. It stops before publication if the key is absent or mismatched. Restrict release tags and review workflow changes before granting access to the key.

For a local release, run the following command after packaging the DMG. It reads `$HOME/.config/ampause/update.key` unless the secret is provided in the environment. The output is a signed `.dmg.update.json` file next to the DMG. Keep all three files together when publishing.

```sh
swift Scripts/SignUpdate.swift sign "dist/Ampause-$version-arm64.dmg"
AMPAUSE_TEST_UPDATE=1 swift test --filter packagedUpdateRoundTrip
```

Only for an independent distribution, `swift Scripts/SignUpdate.swift generate` creates a new key and prints its public part. It refuses to overwrite an existing key. Replacing the trusted key breaks updates from earlier builds unless a transition release is first signed with the old key.

## README screenshots

Run `panelLayout` and `settingsWindowLayout` in English and Russian. Both tests save screenshots in `.build/` for the active language. Use the default panel with Automatic energy mode and a neutral battery indicator, and the General and Statistics pages of the settings window. The Statistics preview uses a continuous day of simulated measurements. Set AMPAUSE_SNAPSHOT_TIME to a Unix timestamp to pin both settings screenshots to the same time. Strip EXIF metadata from each PNG before publication.

```sh
xcrun pngcrush -q -rem eXIf .build/en-default.png Docs/PanelEN.png
xcrun pngcrush -q -rem eXIf .build/en-default-dark.png Docs/PanelDarkEN.png
xcrun pngcrush -q -rem eXIf .build/ru-default.png Docs/Panel.png
xcrun pngcrush -q -rem eXIf .build/ru-default-dark.png Docs/PanelDark.png
xcrun pngcrush -q -rem eXIf .build/en-settings-general.png Docs/GeneralEN.png
xcrun pngcrush -q -rem eXIf .build/en-settings-general-dark.png Docs/GeneralDarkEN.png
xcrun pngcrush -q -rem eXIf .build/ru-settings-general.png Docs/General.png
xcrun pngcrush -q -rem eXIf .build/ru-settings-general-dark.png Docs/GeneralDark.png
xcrun pngcrush -q -rem eXIf .build/en-settings-statistics.png Docs/StatisticsEN.png
xcrun pngcrush -q -rem eXIf .build/en-settings-statistics-dark.png Docs/StatisticsDarkEN.png
xcrun pngcrush -q -rem eXIf .build/ru-settings-statistics.png Docs/Statistics.png
xcrun pngcrush -q -rem eXIf .build/ru-settings-statistics-dark.png Docs/StatisticsDark.png
python3 Scripts/check_public.py
```

## Source archive

Run `python3 Scripts/check_public.py --zip` to validate the project files and create a source archive in `dist/`. It excludes Git metadata, local settings and build products.

[Architecture](Architecture.md)
