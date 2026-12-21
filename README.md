<p align="center">
  <a href="README.md"><strong>English</strong></a> · <a href="README.ru.md">Русский</a>
</p>

<p align="center"><img src="Docs/AppIcon.png" alt="" width="96" height="96"></p>
<h1 align="center">Ampause</h1>
<p align="center">Set a charge limit, top up before a trip or switch to battery power without unplugging your MacBook.</p>
<p align="center">
  <a href="https://github.com/CODENTICO/Ampause/releases/latest"><strong>Download for Mac</strong></a> ·
  <a href="CHANGELOG.md">What’s new</a> ·
  <a href="https://github.com/CODENTICO/Ampause/issues/new/choose">Report a problem</a>
</p>

<p align="center">
  <img src="Docs/PanelDarkEN.png" width="326" alt="Ampause in dark mode with an 80% charge limit">
  <img src="Docs/PanelEN.png" width="326" alt="Ampause in light mode with an 80% charge limit">
</p>

## Installation

Ampause requires a **MacBook with Apple silicon and macOS 15 or later**. Available controls depend on your Mac’s power controller. Quit other charge management apps first.

1. Download the `.dmg` from the [latest release](https://github.com/CODENTICO/Ampause/releases/latest).
2. Open the disk image, drag **Ampause** to **Applications** and eject the image.
3. Launch Ampause from **Applications**. Click the lightning bolt in the menu bar to open the panel.

> [!IMPORTANT]
> Apple has not notarized Ampause. macOS may block the first launch. Review [Apple’s guidance](https://support.apple.com/en-us/102445) before continuing.

## Charging and power

| To | In the panel |
| --- | --- |
| Limit charging | Under **Charge Limit**, choose a preset or set the slider to 10–99%. Confirm the change. To remove the limit, select **No Limit** or move the slider to 100% and confirm. |
| Charge to 100% once | With the adapter connected and a limit set, choose **Charge to 100%**. The previous limit returns at full charge. Choose **Restore …% Limit** to end the top-up early. |
| Use the battery while plugged in | Above 20%, select **Switch to Battery Power** for one hour or until you switch back. Ampause tries to restore adapter power at 20% or when you quit. Your Mac may sleep if you close the lid. |
| Choose an energy mode | Open **Energy Mode** and choose a supported mode for each power source. macOS remembers both choices. |

**Maximum Capacity** compares the battery’s current capacity with its capacity when new, as reported by macOS. During charging, Ampause shows power in watts when a reading is available.

## Settings

Click **…** in the panel or right-click the menu bar icon. Choose a theme, show the battery percentage, toggle indicator colors or change **Launch at Login**. By default, Ampause uses the dark theme and starts at login with the panel closed.

- Green means the adapter is powering your Mac with minimal battery activity. Yellow with a bolt means charging. Orange means the battery is discharging while plugged in. The panel shows battery drain in watts. Red warns of 20% charge or less. Yellow without a bolt indicates Low Power Mode.
- **Discharge to Charge Limit** is off by default. When charge already exceeds your limit, Ampause asks the controller to hold the current level. As the battery drains naturally, Ampause restores your chosen ceiling. The controller percentage can differ from the macOS reading. Enable this setting to apply the selected ceiling immediately and allow the firmware to discharge down to it.
- Enable **Show Time Remaining** to see an estimate based on current usage. It can take about a minute to appear and changes with your workload.
- By default, quitting Ampause restores the limit state and both thresholds read before the first change, even when the limit was off. If an older version never saved the original thresholds, Ampause disables the inherited limit and leaves its thresholds in place.
- Ampause reapplies your chosen percentage at the next launch, including at login. Closing the panel or putting your Mac to sleep leaves the limit active.
- Enable **Keep Charge Limit on Quit** to leave the current thresholds in effect. A temporary higher ceiling stays in place until Ampause adjusts it at the next launch. Confirm **No Limit** to clear the saved percentage.

## Permissions and removal

Viewing readings requires no administrator privileges. macOS may ask for permission to start a temporary helper when restoring a saved limit at launch or when first changing power settings. On upgrade, Ampause recognizes an existing 80% limit with a 78% restart threshold once. Removing that limit on quit also requires authorization. macOS handles authentication. Battery readings stay on your Mac.

If you cancel authorization, click **Try Again** or choose **Refresh** in the menu. Ampause leaves changes made by another app in place on quit. After a crash or restart, check the power source and charge limit.

To uninstall, connect the adapter, end any temporary mode, confirm **No Limit**, turn off **Launch at Login**, quit Ampause and move it to the Trash.

[Security and privacy](SECURITY.md)

## License

Copyright © 2026 [CODENTICO](https://codentico.tech). Ampause is available under the [BSD 2-Clause license](LICENSE).
