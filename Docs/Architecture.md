# Ampause architecture

Ampause uses MVVM. The [package manifest](../Package.swift) separates the menu bar app and the privileged helper. Both use the same charging rules.

| Component | Responsibility |
| --- | --- |
| [Application](../Sources/Ampause/Application) | Connect the app lifecycle, menu bar, windows and update installation. |
| [Views](../Sources/Ampause/Views) and [Presentation](../Sources/Ampause/Presentation) | Render observable state, localize messages and share indicator colors across the panel and menu bar. |
| [View models](../Sources/Ampause/ViewModels) | Coordinate pending commands, readings, preferences and recovery through an injected power client. |
| [Services](../Sources/Ampause/Services) | Supply live readings, power events, login registration and the helper connection. |
| [PowerKit](../Sources/PowerKit) | Define charging policy, controller commands, runtime estimates and the hardware interface. |
| [PowerSystem](../Sources/PowerSystem) | Validate internal battery data, read energy profiles and access controller fields through [SMCBridge](../Sources/SMCBridge). |
| [PowerControl](../Sources/PowerControl) | Validate privileged requests and monitor temporary modes for one session. |

## Sources of truth

| Value | Owner | Consumers |
| --- | --- | --- |
| Installed version | [Info.plist](../Resources/Info.plist) → [AppMetadata.current](../Sources/Ampause/Services/AppMetadata.swift) | Menu, settings, About, diagnostics, update check and installer. Only the packaging tools use the build number. |
| Available version | [AppRelease](../Sources/Ampause/Services/AppRelease.swift) | The updater compares numeric version components and checks the signed manifest and staged app against the offered version. |
| Current charge and power source | [PowerSample](../Sources/Ampause/Services/PowerSample.swift) | One refresh supplies the menu bar, panel, energy profile and settings. The firmware percentage takes precedence only when computing a hold. |
| Confirmed limit | [SavedLimit](../Sources/Ampause/Services/SavedLimit.swift) in preferences | The panel and diagnostics show the requested limit only while the matching thresholds are present. A temporary top-up displays the paused selection. |
| Temporary mode and deadline | [Controller](../Sources/PowerKit/Controller.swift) in the helper | A successful reply supplies the mode, the paused thresholds or the exact adapter recovery deadline. Later readings can end the mode. |
| Charging rules | [PowerPolicy](../Sources/PowerKit/PowerPolicy.swift) and [PowerSettings](../Sources/PowerKit/PowerSettings.swift) | The app and helper share the permitted range, restart gap, battery cutoff and top-up conditions. |

The SwiftPM test host reads the packaging inputs relative to the source file. The distributed app reads its own bundle. Packaging checks that the plist matches the source and that the newest history entry matches the installed version.

## Panel and settings

[AppDelegate](../Sources/Ampause/Application/AppDelegate.swift) handles launch, reopen and termination. [MenuBarController](../Sources/Ampause/Application/MenuBarController.swift) owns the status item, its menu and click handling. [WindowCoordinator](../Sources/Ampause/Application/WindowCoordinator.swift) reuses one [settings window](../Sources/Ampause/Views/SettingsWindow.swift) and one menu bar panel. Both observe the same charge, energy, login and update models. The settings slider keeps a local draft until confirmation. Closing either window leaves charge management active. A right-click opens a short menu of application commands. The settings window reads the localized version history directly from the bundled [changelog](../CHANGELOG.md).

[UpdateCoordinator](../Sources/Ampause/Application/UpdateCoordinator.swift) prepares a confirmed update and requests termination. The delegate waits for pending power operations and recovery before handing installation back to the coordinator. Failed recovery discards the staged update and leaves the application open.

## Reading power state

[PowerEvents](../Sources/Ampause/Services/PowerEvents.swift) keeps one set of system subscriptions and one polling loop. The panel and the visible Battery, Menu Bar and Energy Mode pages use a four-second interval. Other pages and minimized or closed settings use the background interval of one minute when the panel is closed. Source changes and wake events still trigger an immediate read. The panel, Battery page and explicit refreshes request a capacity check. With history enabled, an existing poll can also request one daily report if no report is available for that day. These paths share the same in-flight request.

[PowerReader](../Sources/Ampause/Services/PowerReader.swift) runs the synchronous system calls outside the main actor. It collects one sample and the energy profiles together. While a command is pending, it checks only battery availability. The command-line diagnostic and simulated hardware use the same collection logic.

[PowerRefresh](../Sources/Ampause/ViewModels/PowerRefresh.swift) cancels superseded polls and ignores their results, including results arriving after a command starts. A user refresh still requests a capacity check if a newer event supersedes it. An energy profile change invalidates older profile snapshots. [ReadingsViewModel](../Sources/Ampause/ViewModels/ReadingsViewModel.swift) updates the charge monitor and runtime estimate on the main actor. Hiding the runtime estimate leaves sampling active.

### Local battery history

[ChargeViewModel](../Sources/Ampause/ViewModels/ChargeViewModel.swift) resolves the confirmed target once for the panel and history, independently of pending edits. [ReadingsViewModel](../Sources/Ampause/ViewModels/ReadingsViewModel.swift) takes a value snapshot of the current level and filtered power channels. [HistoryRecorder](../Sources/Ampause/ViewModels/HistoryRecorder.swift) queues readings in order, preserves gaps and retries uncommitted writes. Deletion requires explicit confirmation. Shutdown waits for queued work.

[BatteryHistoryStore](../Sources/Ampause/Services/BatteryHistoryStore.swift) owns the SQLite connection. Charge events are ordered by fractional Unix time and insertion order. Later reports can fill missing fields in the first health report of the local day. [BatteryHistory](../Sources/Ampause/Services/BatteryHistory.swift) calculates usage from raw intervals before [HistorySeries](../Sources/Ampause/Services/HistorySeries.swift) reduces the plotted data. [StatisticsChartData](../Sources/Ampause/Presentation/StatisticsChartData.swift) prepares the axes, lines and charge limit spans without modifying stored readings. The Statistics page does not enable fast polling.

## Changing a charge limit

1. [ChargeViewModel](../Sources/Ampause/ViewModels/ChargeViewModel.swift) keeps UI drafts separate from confirmed values. [ChargeLimitManager](../Sources/Ampause/ViewModels/ChargeLimitManager.swift) plans restoration, changes to the requested cap and adjustments to a temporary hold.
2. [PowerSession](../Sources/Ampause/ViewModels/PowerSession.swift) serializes commands, waits for confirmation and coordinates shutdown. A new command waits for the previous command and its fresh reading to finish.
3. [Session](../Sources/Ampause/Services/Session.swift) reuses the authorized helper connection. The app verifies the bundle and compares the signed helper with the SHA-256 digest linked into the main executable before requesting access. After authorization, the launcher stages a private copy, rechecks its digest and code signature and deletes it when the session ends. The helper sends the [protocol greeting](../Sources/PowerSystem/ControlProtocol.swift) first. Both peers check the marker and version before processing requests.
4. [Controller](../Sources/PowerKit/Controller.swift) applies [PowerPolicy](../Sources/PowerKit/PowerPolicy.swift). [PowerWriter](../Sources/PowerKit/PowerWriter.swift) checks the result and attempts rollback if verification fails.
5. The helper replies with an error code or a success byte and a fixed 15-byte [result](../Sources/PowerKit/PowerCommandResult.swift). A missing register or adapter field cannot confirm a write to that field. Recovery can succeed when unrelated fields are unavailable. The app checks the reply before saving the limit and reads the hardware again before enabling controls.

[Repository checks](../Scripts/check_public.py) restrict module imports, direct access to hardware and bundle metadata, and writes to charge preferences. The [test suite](../Tests/AmpauseTests) exercises the protocol over local sockets with simulated hardware.

## Charge limit lifetime

- The first valid reading after launch triggers restoration. [PreferencesViewModel](../Sources/Ampause/ViewModels/PreferencesViewModel.swift) saves the confirmed percentage, exit preference and original values of `bfF0` (active), `bfD0` (upper) and `bfE0` (lower). An inactive limit still has two stored thresholds. An empty record disables reapplication and prevents repeat migration.
- On upgrade, only the previous login initialization marker together with an active 80/78 limit qualifies for automatic adoption. A 1.8.0 record with zero thresholds and no active field has unknown bounds. For these inherited limits the fallback clears the active flag and keeps the observed thresholds. A new snapshot with an explicit inactive flag can restore genuine zero thresholds.
- Limit commands carry eight validated bytes after the percentage. These encode the expected and original register values in active, upper, lower order, the keep flag and an optional hold level (zero when absent). The helper checks all three fields after authorization, retains the original across edits and verifies the result of each change. It can take responsibility for an existing limit without rewriting it.
- With discharge disabled, an existing charge above the requested ceiling temporarily raises only the upper bound. The restart threshold stays two points below the requested percentage. The app reads `BRSC` as a read-only percentage with the macOS level as a fallback. Only a matching applied pair may be updated as the battery drains, reconnects or ends a top-up. The panel and saved selection retain the requested limit throughout.
- The power source row shows adapter power when macOS reports AC and the adapter is enabled. The header reports battery flow separately, including discharge while plugged in. After a source switch, only measurements timestamped after the switch can supply wattage. On launch, a cached discharge reading that conflicts with the charging flag is ignored until the meter updates. Samples predating a command or older than 150 seconds are also ignored. Discharge below 0.5 W is treated as noise.
- An idle socket read source detects a lost helper without periodic requests. The session stops showing unmonitored timers and top-ups, refreshes the readings and reports the interruption. If a temporary mode was active, the existing panel opens. A saved limit remains available for an explicit retry. A new connection alone cannot confirm recovery of the previous mode.
- [AppDelegate](../Sources/Ampause/Application/AppDelegate.swift) waits for pending changes and the helper's finish acknowledgement before quitting. If restoration fails, the user can stay and retry. A lost connection also triggers cleanup by the helper. Recovery leaves externally changed fields in place and handles temporary battery and top-up modes independently. Loss of the helper or sudden power loss can interrupt recovery.

## Recovery and hardware support

- The helper tracks one temporary operation at a time. A top-up request carries the two observed thresholds, upper first. The helper rechecks them after authorization before disabling the limit. The panel and helper both end the top-up when the disabled register snapshot no longer matches. External changes take precedence.
- The runtime estimate starts a new sample window after a source switch. A cumulative measurement at the transition can establish a baseline. Instantaneous wattage must come from a later measurement.
- Switching to battery requires agreement between the adapter flag and macOS on two consecutive samples. A failed switch triggers an attempt to restore the adapter. A timed override ends after one hour. Reaching 20% or losing the session also triggers recovery.
- Restoration checks the adapter flag independently of the power source because the cable may have been unplugged.
- A missing or unreadable internal battery disables power controls. An accessory or UPS cannot substitute for it.
- [EnergyModeReader](../Sources/PowerSystem/EnergyModeReader.swift) checks each source separately. The selected source stays fixed during authorization. [EnergyModeWriter](../Sources/PowerSystem/EnergyModeWriter.swift) rechecks support and verifies the applied profile. macOS retains these profiles after the session ends.

[Build and test](Building.md) · [Security and privacy](../SECURITY.md)
