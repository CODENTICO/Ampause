# Ampause architecture

Ampause uses MVVM. The [package manifest](../Package.swift) separates the menu bar app and the privileged helper. Both use the same charging rules.

| Component | Responsibility |
| --- | --- |
| [Views](../Sources/Ampause/Views) and [Presentation](../Sources/Ampause/Presentation) | Render observable state, localize messages and share indicator colors across the panel and menu bar. |
| [View models](../Sources/Ampause/ViewModels) | Coordinate pending commands, readings, preferences and recovery through an injected power client. |
| [Services](../Sources/Ampause/Services) | Supply live readings, power events, login registration and the helper connection. |
| [PowerKit](../Sources/PowerKit) | Define charging policy, controller commands, runtime estimates and the hardware interface. |
| [PowerSystem](../Sources/PowerSystem) | Validate internal battery data, read energy profiles and access controller fields through [SMCBridge](../Sources/SMCBridge). |
| [PowerControl](../Sources/PowerControl) | Validate privileged requests and monitor temporary modes for one session. |

## Changing a charge limit

1. [ChargeViewModel](../Sources/Ampause/ViewModels/ChargeViewModel.swift) holds the slider value as a draft. Confirmation sends one command through the power client.
2. [Session](../Sources/Ampause/Services/Session.swift) reuses the authorized helper connection. The app verifies the bundled helper before requesting access.
3. [Controller](../Sources/PowerKit/Controller.swift) applies [PowerPolicy](../Sources/PowerKit/PowerPolicy.swift). [PowerWriter](../Sources/PowerKit/PowerWriter.swift) checks the result and attempts rollback if verification fails.
4. [ReadingsViewModel](../Sources/Ampause/ViewModels/ReadingsViewModel.swift) refreshes the panel. A confirmed charging request can show a pending wattage until a fresh reading arrives. Hiding the runtime estimate leaves sampling active.

## Charge limit lifetime

- The first valid reading after launch triggers restoration. [PreferencesViewModel](../Sources/Ampause/ViewModels/PreferencesViewModel.swift) saves the confirmed percentage, exit preference and original values of `bfF0` (active), `bfD0` (upper) and `bfE0` (lower). An inactive limit still has two stored thresholds. An empty record disables reapplication and prevents repeat migration.
- On upgrade, only the previous login initialization marker together with an active 80/78 limit qualifies for automatic adoption. A 1.8.0 record with zero thresholds and no active field has unknown bounds. For these inherited limits the fallback clears the active flag and keeps the observed thresholds. A new snapshot with an explicit inactive flag can restore genuine zero thresholds.
- Limit commands carry eight validated bytes after the percentage. These encode the expected and original register values in active, upper, lower order, the keep flag and an optional hold level (zero when absent). The helper checks all three fields after authorization, retains the original across edits and verifies the result of each change. It can take responsibility for an existing limit without rewriting it.
- With discharge disabled, an existing charge above the requested ceiling temporarily raises only the upper bound. The restart threshold stays two points below the requested percentage. The app reads `BRSC` as a read-only percentage with the macOS level as a fallback. Only a matching applied pair may be updated as the battery drains, reconnects or ends a top-up. The panel and saved selection retain the requested limit throughout.
- The power source row uses signed battery power and measured input from the adapter. Battery drain takes precedence over a connected cable and a reached limit. A draw below 0.5 W is treated as noise. Meter samples predating a command or older than 150 seconds cannot confirm adapter power. Energy profiles and manual switching still follow the physical connection.
- [AppDelegate](../Sources/Ampause/Application/AppDelegate.swift) waits for pending changes and the helper's finish acknowledgement before quitting. If restoration fails, the user can stay and retry. A lost connection also triggers cleanup by the helper. Recovery leaves externally changed fields in place and handles temporary battery and top-up modes independently. Loss of the helper or sudden power loss can interrupt recovery.

## Recovery and hardware support

- The helper tracks one temporary operation at a time. A top-up saves the previous thresholds until full charge, cancellation or session closure. A new limit takes precedence.
- Switching to battery requires agreement between the adapter flag and macOS on two consecutive samples. A failed switch triggers an attempt to restore the adapter. A timed override ends after one hour. Reaching 20% or losing the session also triggers recovery.
- Restoration checks the adapter flag independently of the power source because the cable may have been unplugged.
- A missing or unreadable internal battery disables power controls. An accessory or UPS cannot substitute for it.
- [EnergyModeReader](../Sources/PowerSystem/EnergyModeReader.swift) checks each source separately. The selected source stays fixed during authorization. [EnergyModeWriter](../Sources/PowerSystem/EnergyModeWriter.swift) rechecks support and verifies the applied profile. macOS retains these profiles after the session ends.

[Build and test](Building.md) · [Security and privacy](../SECURITY.md)
