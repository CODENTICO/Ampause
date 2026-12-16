# Releasing Ampause

[English](../README.md) · [Русский](../README.ru.md) · [Security](../SECURITY.md)

## Prepare the release

1. Set the three-part `CFBundleShortVersionString` and increment `CFBundleVersion` in [Info.plist](../Resources/Info.plist).
2. Replace the contents of [CHANGELOG.md](../CHANGELOG.md) with one `## X.Y.Z` section for this release. Include `### English` and `### Русский` notes and the signing disclosure. Update the example checksum command in each README.
3. Review both localizations. The panel test saves PNGs in `.build/` named after the active language, scenario and theme. Use the neutral battery in Automatic mode for the README.

| Snapshot | Destination |
| --- | --- |
| `en-default.png` | [Light, English](PanelEN.png) |
| `en-default-dark.png` | [Dark, English](PanelDarkEN.png) |
| `ru-default.png` | [Light, Russian](Panel.png) |
| `ru-default-dark.png` | [Dark, Russian](PanelDark.png) |

## Verify locally

Use an Apple silicon Mac with Xcode 26.3 to match CI. Start in the project root with a clean output directory. Run the optional window test only in an interactive desktop session.

```sh
./Scripts/check.sh
AMPAUSE_TEST_WINDOW=1 swift test
python3 Scripts/check_public.py --zip
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
./Scripts/release.sh "v$version"
(cd dist && shasum -a 256 -c "Ampause-$version-arm64.dmg.sha256")
```

The local source ZIP contains only the files selected by the publication checker. It excludes build state, Git metadata and developer settings. For a reproducible check, extract it to a new directory and run the checks and packaging there.

Review `dist/notes.md` in both languages. The release script extracts these notes from the matching version in `CHANGELOG.md`. Both local and GitHub builds use ad hoc signatures for `PowerControl` and `Ampause.app`. The DMG is unsigned. The release has no Apple notarization.

Open the DMG and check that the Applications shortcut points to `/Applications`. In the mounted image, verify the packaged copy before installing it. Adjust the volume name if another image is already mounted.

```sh
app=/Volumes/Ampause/Ampause.app
codesign --verify --deep --strict "$app"
codesign --verify --strict "$app/Contents/Helpers/PowerControl"
"$app/Contents/MacOS/Ampause" --verify-bundle
cmp LICENSE "$app/Contents/Resources/LICENSE.txt"
```

Check the English and Russian language files and eject the image. Use `--status` for a read-only diagnostic on a supported Mac. Do not start a second interactive copy.

## GitHub Actions

[CI](../.github/workflows/ci.yml) runs on pushes to `main` and pull requests targeting `main`. To check a branch manually, open **Actions → CI → Run workflow**. CI scans for secrets, compiles the app and helper, checks the code and documentation, and runs the tests. It creates no DMG or downloadable build artifact.

[Release](../.github/workflows/release.yml) runs its jobs only when a push creates a new tag matching `v*`. Moving or deleting a tag skips these jobs. Release calls CI for the tagged commit. Once the checks pass, the packaging script requires the tag to equal `v` followed by the exact version in `Info.plist`.

The macOS job builds and verifies the arm64 installer. It passes the DMG, checksum and bilingual notes to the publishing job in the `ampause-release` artifact, retained for three days. Only the publishing job has write access to repository contents.

## Before the first source commit

- Review `git diff --cached --stat` and `git diff --cached --check`. Confirm that the staged files include both workflows, the license and the localized resources. Exclude credentials, local build products and personal paths.
- Check the Git author and committer locally with `git var GIT_AUTHOR_IDENT` and `git var GIT_COMMITTER_IDENT`. Use the GitHub-provided `noreply` address for privacy. Keep the private SSH key on the signing machine.
- Check that GitHub Actions can run the pinned actions and that the release job can request `contents: write`. These builds require no Apple signing secrets. Restrict changes to release tags and enable private vulnerability reporting.

## Publish from a reviewed commit

Confirm that the push destination is [CODENTICO/Ampause](https://github.com/CODENTICO/Ampause). Push the reviewed source commit to `main` first. Wait for CI to pass and check the commit signature on GitHub. Verify that the release commit contains both workflows and that the version tag is unused.

Annotated tags also include the tagger's name and email address. Check the identity again before tagging. With commit signing configured, use `git tag -s` to sign the tag explicitly. A Git signature covers the Git object. The DMG has its own checksum.

**Pushing a new matching version tag triggers publication.** Run the following only after the reviewed commit is on the remote and publication is intended.

```sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
git tag -s "v$version" -m "Ampause $version"
git push origin "v$version"
```

The publishing job verifies the checksum again and publishes the DMG, checksum and bilingual notes. GitHub generates source archives from the tagged commit. The published DMG can differ from a local build, so verify it against the checksum from the same release. Issue a new version for corrections.
