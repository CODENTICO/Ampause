<p align="center">
  <a href="README.md"><strong>English</strong></a> · <a href="README.ru.md">Русский</a>
</p>

<p align="center"><img src="Docs/AppIcon.png" alt="" width="96" height="96"></p>
<h1 align="center">Ampause</h1>
<p align="center">Control charging and switch power sources from your MacBook menu bar.</p>
<p align="center">
  <a href="https://codentico.tech">Website</a> ·
  <a href="https://github.com/CODENTICO/Ampause/releases"><strong>GitHub Releases</strong></a> ·
  <a href="CHANGELOG.md">What’s new</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <img src="Docs/PanelDarkEN.png" width="326" alt="Ampause in dark mode with an 80% charge limit">
  <img src="Docs/PanelEN.png" width="326" alt="The same controls in light mode">
</p>

Ampause is a native macOS app for MacBooks that spend much of the day plugged in. Keep a charge limit at your desk, top up to 100% before a trip, or run on battery without unplugging the cable.

## Requirements

- A MacBook with Apple silicon, a built-in battery and macOS 15 or later.
- Compatible power controller firmware. Ampause uses an undocumented AppleSMC interface. Hardware access can vary by Mac model and firmware version.
- Administrator approval to change power settings. Viewing the battery level and capacity does not require approval.

On a MacBook Pro with M4 Pro running macOS 15.8.3, we verified power readings, the configured charge limit and a switch to battery power and back with the cable connected. The test suite simulates hardware writes. Avoid running multiple utilities that control charging at the same time.

## Installation

1. Use the arm64 `.dmg` and matching `.sha256` file from the same build. Published builds appear on [GitHub Releases](https://github.com/CODENTICO/Ampause/releases). You can also [build locally](#build-from-source).
2. In the folder containing both files, check the download. For version 1.7.5, run `shasum -a 256 -c Ampause-1.7.5-arm64.dmg.sha256`. The result should end in `OK`.
3. Quit any running copy of Ampause. Open the disk image, drag **Ampause** to **Applications**, eject the image and launch the installed app.
4. Click the lightning bolt in the menu bar to open the panel. Right-click or Control-click the icon to open the same settings menu as the **…** button in the panel.

> [!IMPORTANT]
> `Ampause.app` and its `PowerControl` helper have ad hoc signatures. The DMG is unsigned. The release has no Apple notarization, so macOS may block the first launch. Review [Apple’s guidance](https://support.apple.com/en-us/102445) or [build locally](#build-from-source). The SHA-256 checksum lets you check the download. Neither the checksum nor the ad hoc signatures verify the developer’s identity.

## Using Ampause

| Goal | How it works |
| --- | --- |
| Limit charging | Drag the slider or choose a preset, then confirm. Limits range from 10% to 99%. **No Limit** allows 100%. |
| Top up before leaving | With the adapter connected and a limit in place, choose **Charge to 100%**. The action is disabled at 100%. Choose **Restore …% Limit** to end the top-up early. |
| Use battery power while plugged in | Above 20%, select **Switch to Battery Power** for an hour or until you switch back. Confirmation from macOS can take a few seconds. Ampause attempts to re-enable the adapter if confirmation fails, at 20% charge or when you quit. Your Mac may sleep with the lid closed. |
| Choose an energy mode | Open **Energy Mode** and select a mode under **On Battery** or **On Power Adapter**. The active source appears first when both profiles are available. Each group lists only supported modes and marks its selected mode with a checkmark. |
| Check battery health | **Maximum Capacity** shows the capacity relative to a new battery, as reported by macOS. A dash means the reading is unavailable. Use **Refresh** to request a new reading. |
| Understand the charging indicator | On adapter power, set a limit above the current charge or select **Charge to 100%**. Once the controller accepts the request, **Charging** appears with a spinner. Watts replace the spinner when macOS confirms charging and supplies a fresh power reading. If no reading arrives, Ampause shows the system status on the first refresh after 65 seconds. |

**Energy modes.** The panel shows the current source’s setting below the optional time estimate. You can edit either profile while plugged in or on battery. Ampause reads [macOS energy settings](https://support.apple.com/en-us/101613) and saves changes in macOS, where they remain after you quit. If the system cannot confirm a profile or its available modes, Ampause hides that group.

**Charge indicator colors.** The menu bar bolt and the battery fill in the panel turn green when the panel shows Charging, including while waiting for a power reading. When the Mac isn't charging, both turn red at 20% or below, or yellow above 20% in Low Power Mode. They stay neutral otherwise. Colors are on by default. Turn off **Show Charge Indicator in Color** to make both icons monochrome. The battery still shows a bolt while charging.

**Preferences.** The default appearance is Dark. Open **… → Appearance** to choose System, Light or Dark. Ampause preserves your choice across updates. **Show Battery Percentage in Menu Bar** is on by default. Hover over the icon to check the percentage even when it’s hidden. English and Russian follow your macOS language preferences. English is the fallback.

**Launch at Login.** On first launch of the installed app, Ampause requests automatic startup by default. This also applies when upgrading from a version that did not record your choice. If macOS asks, approve it in System Settings. At login, only the menu bar icon appears. Turn off **Launch at Login** above **Quit Ampause** to keep it off on subsequent launches.

**Time remaining.** Enable **Show Time Remaining** in **…** to display the estimate. The row is hidden by default. Ampause still calculates the estimate in memory. On battery it prefers the macOS estimate. When running on adapter power or when macOS has no estimate, it uses up to five minutes of recent power readings. The local estimate needs about a minute of samples after launch, wake or a power source change. A spinner appears while the estimate is being calculated. Actual runtime can change with workload. Hover over the estimate for details.

## Permissions and recovery

On the first power change after launch, macOS asks for authorization to run the bundled **PowerControl** helper. macOS handles the password. Ampause reuses the helper until the connection ends or you quit. Closing the panel keeps the app running. No permanent privileged service is installed.

- Ordinary limits may remain in the controller after you quit. Ampause does not reapply a limit at boot.
- During a temporary top-up the helper tries to restore the previous limit at 100%, on cancellation or when the session ends. It keeps a new limit that is already active. Closing the panel does not cancel the top-up.
- The helper checks temporary modes on incoming requests and after 15 seconds of inactivity while the Mac is awake. If battery data disappears, it attempts to restore the adapter or previous limit. Adapter recovery requires a valid adapter reading but can proceed without charge thresholds. Check the source and limit after a crash or restart.
- If the battery or controller cannot be read, power controls are hidden. Ampause retries automatically. You can also choose **Try Again**. On a recognized desktop Mac the app exits.
- To uninstall, reconnect the adapter, end any temporary mode, select and confirm **No Limit**, disable **Launch at Login** if enabled, quit Ampause and move the app to the Trash.

## Build from source

Use Xcode with Swift 6 on an Apple silicon Mac. CI uses Xcode 26.3. There are no third-party Swift package dependencies. Extract the source archive or use a local checkout. Run these commands from the directory containing `Package.swift`.

```sh
./Scripts/check.sh
./build.sh
open ./Ampause.app
```

For a local installer, run `./Scripts/release.sh`. The image and checksum appear in `dist/`. Read the current state without changing the controller using `./Ampause.app/Contents/MacOS/Ampause --status`. Use the complete app bundle for power changes.

[CI](.github/workflows/ci.yml) compiles and tests the project on pushes to `main` and pull requests targeting `main`. You can also run it from **Actions → CI → Run workflow**. Only the [Release workflow](.github/workflows/release.yml) packages and publishes the DMG on GitHub, after a new tag matching the app version passes the [release checks](Docs/Releasing.md#github-actions).

[Architecture](Docs/Architecture.md) · [Contributing](CONTRIBUTING.md) · [Releases](Docs/Releasing.md) · [Security](SECURITY.md)

## License and attribution

Developed by [inkhex](https://github.com/inkhex) at [CODENTICO](https://codentico.tech).

[BSD 2-Clause](LICENSE) · Copyright (c) 2026, [CODENTICO](https://codentico.tech)

When redistributing source, retain the copyright notice including the CODENTICO website, conditions and disclaimer. For binaries, reproduce them in the accompanying documentation or materials. Ampause includes a copy in `Contents/Resources/LICENSE.txt`.
