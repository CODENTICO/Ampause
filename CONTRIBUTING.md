# Contributing to Ampause

[English](README.md) · [Русский](README.ru.md) · [Architecture](Docs/Architecture.md)

Bug reports and pull requests are welcome in English or Russian. For suspected security issues, follow [SECURITY.md](SECURITY.md).

## Local checks

Use Apple silicon, macOS 15 or later and Xcode 26.3 to match CI. Run commands from the repository root.

```sh
xcrun swift-format format --in-place --recursive Package.swift Sources Tests Scripts
./Scripts/check.sh
./build.sh
```

To exercise menu bar positioning and resizing, run `AMPAUSE_TEST_WINDOW=1 swift test` in an interactive desktop session. A temporary test window appears. Test actions use a simulated controller.

## Pull requests

- Keep views focused on rendering. Put interaction state in a view model and charging rules in PowerKit.
- Add a regression test for behavior changes. Use `PowerClient.simulated` for view models and `TestHardware` for power commands. Tests must never prompt for administrator access or change real power settings.
- Update both strings tables and both README files for user-facing changes. For layout changes, check both themes and languages. Panel tests save example images in `.build/`. Use the default panel in Automatic mode with a neutral battery for the README images. See [the release checklist](Docs/Releasing.md).
- Describe what changed and which checks you ran. Omit serial numbers, personal paths and raw system reports.
- Keep installers, build products, keys and credentials out of commits.
- Write code comments in English. Use the localization tables for user-facing text.
- The publication checks use Python 3 and the standard library. They validate local documentation links and the current release entry. Run `python3 Scripts/check_public.py --zip` to inspect the exact contents of a local source distribution.
