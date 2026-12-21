<p align="right"><strong>English</strong> · <a href="README.ru.md">Русский</a></p>

<h1 align="center">
  <img src="Docs/AppIcon.png" alt="" width="80" height="80"><br>
  Ampause
</h1>

<p align="center">
  <strong>A free, open-source battery charge limiter for Apple silicon MacBooks.</strong><br>
  Set an 80% daily limit or charge to 100% before a trip, right from the macOS menu bar.
</p>

<p align="center">
  <a href="https://github.com/CODENTICO/Ampause/releases/latest"><strong>Download for Mac</strong></a>
  &nbsp;·&nbsp; Apple silicon &nbsp;·&nbsp; macOS 15+
</p>

<p align="center">
  <img src="Docs/PanelDarkEN.png" width="326" alt="Ampause menu bar panel in dark mode with an 80% charge limit">
  <img src="Docs/PanelEN.png" width="326" alt="Ampause menu bar panel in light mode with an 80% charge limit">
</p>

<p align="center">
  <a href="#installation">Installation</a> &nbsp;·&nbsp;
  <a href="#faq">FAQ</a> &nbsp;·&nbsp;
  <a href="CHANGELOG.md">What’s new</a>
</p>

## Features

- **Charge limits from 10% to 99%.** Ampause remembers your limit and reapplies it at launch.
- **One-time charge to 100%.** Your previous limit returns automatically at full charge.
- **Power source control.** Switch to battery power without unplugging your MacBook.
- **Battery health and runtime.** Check maximum capacity and estimated time remaining.
- **Live wattage.** See how much power flows into or out of the battery.
- **Battery statistics.** Compare battery level, Mac power usage and charging power over any date range.
- **In-app updates.** Ampause checks the update signature before installation.

## Installation

Ampause requires a **MacBook with Apple silicon and macOS 15 or later**. Quit other charge management apps first.

> [!WARNING]
> Ampause interacts with your MacBook’s power controller. Its behavior may vary depending on your MacBook model and macOS version.
>
> Ampause is provided “as is” without any warranties. Use it at your own risk. To the extent permitted by applicable law, the developer is not liable for any damage resulting from its use.

1. Download the `.dmg` from the [latest release](https://github.com/CODENTICO/Ampause/releases/latest).
2. Open the disk image, drag **Ampause** to **Applications** and eject the image.
3. Launch Ampause from **Applications**. Click the lightning bolt in the menu bar to open the panel.

> [!IMPORTANT]
> Apple has not notarized Ampause. macOS may block the first launch. Review [Apple’s guidance](https://support.apple.com/en-us/102445) before continuing.

## Charging and power

**Set a charge limit.** Click the lightning bolt in the menu bar. Under **Charge Limit**, choose a preset or use the slider and confirm. To clear the saved limit, select **No Limit** or move the slider to 100% and confirm.

**Top up before a trip.** With the adapter connected and a limit set, choose **Charge to 100%**. Choose **Restore …% Limit** to end the top-up early.

**Switch to battery power.** Above 20% charge, select **Switch to Battery Power** and choose **For One Hour** or **Until I Switch Back**. Ampause tries to restore adapter power at 20% or when you quit. Your Mac may sleep if you close the lid.

**Choose an energy mode.** Open **Energy Mode** and choose a supported mode for each power source. macOS remembers both choices.

<details>
<summary><strong>What do the indicator colors and battery readings mean?</strong></summary>

- **Green** means your Mac is running on adapter power with minimal battery activity.
- **Yellow with a bolt** means charging. **Yellow without a bolt** indicates Low Power Mode.
- **Orange** means the battery is discharging while the adapter is connected.
- **Red** warns of 20% charge or less.

The charging rate appears next to the settings gear as soon as a fresh reading is available. If the battery drains while the adapter is connected, the **Power Source** row shows the drain rate.

**Maximum Capacity** compares the battery’s current capacity with its capacity when new, as reported by macOS. This row also briefly shows the result of **Refresh Readings**.

Enable **Show Time Remaining** to see how long your battery may last. The first estimate can take about a minute and changes with your workload.

</details>

## Settings and updates

In Settings, choose a language, theme or energy mode, configure login and customize the menu bar icon. By default, Ampause uses the dark theme and starts at login with the panel closed.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/GeneralDarkEN.png">
    <img src="Docs/GeneralEN.png" width="49%" alt="Ampause General settings with language, appearance and update options">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/StatisticsDarkEN.png">
    <img src="Docs/StatisticsEN.png" width="49%" alt="Ampause Statistics showing 24 hours of battery level, Mac power usage, charging and discharging">
  </picture>
  <br>
  <em>The charts show 24 hours of sample data.</em>
</p>

<details>
<summary><strong>View larger screenshots of General and Statistics</strong></summary>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/GeneralDarkEN.png">
    <img src="Docs/GeneralEN.png" width="100%" alt="Ampause General settings with language, appearance and update options">
  </picture>
</p>
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/StatisticsDarkEN.png">
    <img src="Docs/StatisticsEN.png" width="100%" alt="Ampause Statistics showing 24 hours of battery level, Mac power usage, charging and discharging">
  </picture>
</p>

</details>

Open **Settings → Statistics** to view the last 24 hours, 7 days, 30 days or all recorded history. Choose **Custom** and use **From** and **Through** to pick the first and last days. Both dates are included. For a single day, choose the same date in both calendars.

Use the arrows beside the dates to move by the length of the selected period. Hover over a chart or use the arrow keys to inspect the same moment across all three charts.

**Mac Power Usage** shows how much power the Mac uses when the system provides this reading. **Charging and Discharging** shows power flowing into the battery above zero and out of it below zero. Both scales adapt to the selected period. **Battery** settings also show the cycle count next to maximum capacity.

Recording is on by default. Ampause keeps readings on this Mac and excludes gaps from usage estimates. You can pause recording or clear all history in **Statistics**.

<div align="center">

| Action | How to access it |
| :--- | :--- |
| Open settings | Click the gear in the panel or press <kbd>⌘</kbd> <kbd>,</kbd> |
| Search settings | <kbd>⌘</kbd> <kbd>F</kbd> |
| Refresh battery readings | <kbd>⌘</kbd> <kbd>R</kbd> in the panel |
| View the version, check for updates or quit | Right-click the menu bar icon |

</div>

<details>
<summary><strong>How do I check for and install updates?</strong></summary>

Ampause checks GitHub for a new release once a day. In **General → Updates** you can disable automatic checks or choose **Check for Updates** to check manually.

When an update is available, review the changes and choose **Later** or **Install Update**. After confirmation, Ampause downloads and verifies the disk image, ends the current power management session and restarts. Installation requires a writable Applications folder. macOS may ask for permission to open the app or restore your charge limit.

**If you use 1.11.1 or earlier**, install the [latest version](https://github.com/CODENTICO/Ampause/releases/latest) manually from the DMG. Versions 1.11.0 and 1.11.1 can hang before restarting. Starting with 1.11.2, choose **Show Update Progress…** to reopen the update window if you close it.

</details>

## FAQ

<details>
<summary><strong>How do I limit MacBook charging to 80%?</strong></summary>

Click the lightning bolt in the menu bar. Under **Charge Limit**, choose **80%** and click **Set to 80%**. With this limit, charging is set to resume at 78%. You can preview the restart threshold in **Battery** settings before confirming.

</details>

<details>
<summary><strong>Can I use my MacBook plugged in without charging the battery?</strong></summary>

Yes. At the limit, charging pauses and your MacBook can keep running on adapter power. If the battery is already above the limit, say at 90% with an 80% limit, Ampause won’t force it to discharge by default.

As the battery drains naturally, Ampause lowers the temporary ceiling to your chosen limit. Enable **Discharge to Charge Limit** to apply that limit immediately and allow the firmware to discharge down to it. The controller and macOS can report slightly different levels.

</details>

<details>
<summary><strong>What happens to my charge limit when I quit Ampause?</strong></summary>

The limit stays active when you close the panel, close settings or put your Mac to sleep. By default, quitting Ampause restores the limit state and both thresholds read before the first change. Ampause reapplies your chosen percentage at the next launch, including at login.

Enable **Keep Limit After Quitting** to leave the current thresholds in effect. A temporary higher ceiling stays in place until Ampause adjusts it at the next launch.

On the first launch after upgrading from an older version, Ampause can adopt an existing 80% limit with a 78% restart threshold. If the original thresholds are unknown, Ampause disables the inherited limit on quit and leaves its thresholds in place. Removing that limit also requires authorization.

</details>

<details>
<summary><strong>Which MacBooks does Ampause support?</strong></summary>

Ampause works on MacBook Air and MacBook Pro models with Apple silicon running macOS 15 or later. Available controls depend on your Mac’s power controller.

</details>

<details>
<summary><strong>Does Ampause work offline?</strong></summary>

Yes. Charge controls, battery readings, help and version history work offline. Checking for and downloading updates requires access to GitHub. Battery readings stay on your Mac.

</details>

<details>
<summary><strong>Is Ampause free and open source?</strong></summary>

Yes. The [source code](Sources) is available under the [BSD 2-Clause license](LICENSE).

</details>

## Permissions and removal

Viewing readings requires no administrator privileges. macOS may ask for permission to start a temporary helper when restoring a saved limit at launch or when first changing power settings. macOS handles authentication.

If you cancel authorization, click **Try Again** or choose **Refresh Readings** in the menu. Ampause leaves changes made by another app in place on quit. After a crash or restart, check the power source and charge limit.

**To uninstall**, connect the adapter, end any temporary mode, confirm **No Limit**, turn off **Launch at Login**, quit Ampause and move it to the Trash.

---

<p align="center">
  <a href="https://github.com/CODENTICO/Ampause/issues/new/choose">Report a problem</a> &nbsp;·&nbsp;
  <a href="SECURITY.md">Security and privacy</a> &nbsp;·&nbsp;
  <a href="LICENSE">BSD 2-Clause</a> &nbsp;·&nbsp;
  © 2026 <a href="https://codentico.tech">CODENTICO</a>
</p>
