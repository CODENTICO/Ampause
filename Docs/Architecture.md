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

## Recovery and hardware support

- The helper tracks one temporary operation at a time. A top-up saves the previous thresholds until full charge, cancellation or session closure. A new limit takes precedence.
- Switching to battery requires agreement between the adapter flag and macOS on two consecutive samples. A failed switch triggers an attempt to restore the adapter. A timed override ends after one hour. Reaching 20% or losing the session also triggers recovery.
- Restoration checks the adapter flag independently of the power source because the cable may have been unplugged.
- A missing or unreadable internal battery disables power controls. An accessory or UPS cannot substitute for it.
- [EnergyModeReader](../Sources/PowerSystem/EnergyModeReader.swift) checks each source separately. The selected source stays fixed during authorization. [EnergyModeWriter](../Sources/PowerSystem/EnergyModeWriter.swift) rechecks support and verifies the applied profile. macOS retains these profiles after the session ends.

[Build and test](Building.md) · [Security and privacy](../SECURITY.md)
