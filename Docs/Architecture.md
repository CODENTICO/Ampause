# Architecture

[English](../README.md) · [Русский](../README.ru.md)

Ampause uses **Model–View–ViewModel (MVVM)**. SwiftUI renders observable state. View models decide what the user can do and coordinate work. The model owns charging rules. Hardware access stays behind adapters.

## Responsibilities

| Area | Owns | Dependency boundary |
| --- | --- | --- |
| [Views](../Sources/Ampause/Views) | Panel layout, menu, slider, accessibility and window positioning | Read view model state and send user actions. No hardware or service imports. |
| [ViewModels](../Sources/Ampause/ViewModels) | Draft limits, confirmation, pending commands, errors, preferences and login state | Use the injected power client and login service. No SwiftUI or IOKit. |
| [Presentation](../Sources/Ampause/Presentation) | Localized messages, units, status labels and display themes | Translate model values for users. |
| [PowerKit](../Sources/PowerKit) | Commands, thresholds, controller policy, charge status, runtime estimation and the `Hardware` protocol | Foundation and the Swift standard library only. |
| [Services](../Sources/Ampause/Services) | Power events, authorization, telemetry, system reports, login adapter and composition of `PowerClient` | Supply live implementations or accept test doubles. |
| [PowerSystem](../Sources/PowerSystem) | Battery source validation, SMC register mapping and local communication | Implements `Hardware` using [SMCBridge](../Sources/SMCBridge). |
| [Application](../Sources/Ampause/Application) | App lifecycle, menu bar integration and read-only diagnostics | Wires the app together. |
| [PowerControl](../Sources/PowerControl) | Temporary privileged process, command decoding and monitoring loop | Runs the same `PowerKit.Controller` exercised in tests. No UI dependencies. |

The [package manifest](../Package.swift) defines compile-time dependencies. Arrows below point to the target being imported.

```mermaid
flowchart LR
    Ampause --> PowerKit
    Ampause --> PowerSystem
    PowerControl --> PowerKit
    PowerControl --> PowerSystem
    PowerSystem --> PowerKit
    PowerSystem --> SMCBridge
```

## Ownership

- [ChargeViewModel](../Sources/Ampause/ViewModels/ChargeViewModel.swift) coordinates user commands, editing and temporary modes. [ChargePanelState](../Sources/Ampause/Presentation/ChargePanelState.swift) projects those values into the available controls.
- [ReadingsViewModel](../Sources/Ampause/ViewModels/ReadingsViewModel.swift) publishes readings from a single refresh, tracks charge status and maintains the runtime meter. [BatteryHealth](../Sources/Ampause/ViewModels/BatteryHealth.swift) owns the capacity cache and cancels stale work.
- [PowerEvents](../Sources/Ampause/Services/PowerEvents.swift) owns wake notifications, power notifications and polling. The application delegate coordinates lifecycle and presentation.
- [Session](../Sources/Ampause/Services/Session.swift) owns the connection. [PowerHelper](../Sources/Ampause/Services/PowerHelper.swift) verifies the signed bundle before [Authorization](../Sources/Ampause/Services/Authorization.swift) requests privileges.
- [Controller](../Sources/PowerKit/Controller.swift) enforces mode policy. [PowerWriter](../Sources/PowerKit/PowerWriter.swift) owns write ordering, readback and rollback.

## Appearance and widgets

[PreferencesViewModel](../Sources/Ampause/ViewModels/PreferencesViewModel.swift) stores the selected [display theme](../Sources/Ampause/Presentation/DisplayTheme.swift). Missing or invalid preferences default to Dark. At launch and on changes, the application delegate sets the AppKit appearance for Ampause. System mode clears the override so the app follows macOS. The [app icon generator](../Scripts/Icon.swift) and [menu bar indicator](../Sources/Ampause/Views/MenuBarIcon.swift) both draw [the same vector mark](../Sources/Ampause/Presentation/AmpauseMark.swift).

[ChargeIndicator](../Sources/Ampause/Presentation/ChargeIndicator.swift) combines charge status, the active energy profile and the color preference. [MenuBarState](../Sources/Ampause/Presentation/MenuBarState.swift) and [BatteryGauge](../Sources/Ampause/Views/Widgets/BatteryGauge.swift) use this shared state. Each surface resolves its own background contrast. The charging symbol inside the gauge stays visible in monochrome.

[SettingsMenu](../Sources/Ampause/Views/SettingsMenu.swift) supplies the same SwiftUI controls to the panel and to an AppKit hosting menu. The status button explicitly opens the hosting menu on secondary clicks and Control-clicks, leaving primary clicks available for the panel.

[MenuBarButton](../Sources/Ampause/Views/MenuBarButton.swift) keeps the ring and optional digits in one template image. macOS controls their tint and highlight. For colored states, [MenuBarBoltView](../Sources/Ampause/Views/MenuBarBoltView.swift) draws only the bolt over the template and passes clicks to the button. The tooltip and accessibility value include the charge level even when the percentage is hidden.

The [header](../Sources/Ampause/Views/ChargeHeader.swift) keeps the battery, 21 pt percentage, status and 15 pt menu symbol in one 54 pt row. A charging request replaces the wattage with a spinner until a new reading arrives or the wait expires. The [runtime row](../Sources/Ampause/Views/Widgets/DetailRow.swift) has an independent spinner. Its visibility preference never controls sampling.

[PanelPalette](../Sources/Ampause/Presentation/PanelPalette.swift) reads the effective color scheme and contrast from the SwiftUI environment. Use its semantic colors for custom drawing and secondary labels. Keep native controls and primary text adaptive.

[ChargePanel](../Sources/Ampause/Views/ChargePanel.swift) composes the header, details, editor, notices and actions. [Widgets](../Sources/Ampause/Views/Widgets) take values, bindings and closures. They own visual details and accessibility. Feature views connect them to view models. For example, the slider edits an integer binding and the editor passes the change to the draft through the panel.

## Energy modes

[EnergyModeReader](../Sources/PowerSystem/EnergyModeReader.swift) checks support separately for battery and adapter using the optional IOKit functions `IOPMFeatureIsAvailable` and `IOPMCopyPMPreferences`. These interfaces are outside the public SDK. Missing symbols, unknown values and inconsistent capabilities suppress the affected controls. The app never probes by writing a setting.

[EnergyModeViewModel](../Sources/Ampause/ViewModels/EnergyModeViewModel.swift) refreshes both profiles with the power readings. The active source determines the value in [EnergyModeMenu](../Sources/Ampause/Views/Widgets/EnergyModeMenu.swift) and the first section. Each choice captures its own source before authorization. A cable change cannot redirect a pending request.

The existing session carries one of six [energy mode requests](../Sources/PowerKit/EnergyMode.swift). The helper checks temporary charge recovery and battery presence, then [EnergyModeWriter](../Sources/PowerSystem/EnergyModeWriter.swift) validates support again, calls the system utility for the requested source and reads back the result. macOS retains the profiles when the session ends.

## How a limit changes

1. The slider calls `ChargeViewModel.choose`. Only the draft changes.
2. Confirmation calls `confirmLimit`. The view model allows one pending command and sends it through its injected `PowerClient`.
3. The live client reuses one `Session`. The first command requests macOS authorization for the bundled helper. The channel carries a fixed command byte and a result byte.
4. The helper validates the request against current hardware state. The writer reads the result back and attempts to restore the previous settings if verification fails.
5. The view model updates the charge monitor and refreshes the readings. The view renders the new state. The helper monitors temporary modes and attempts restoration when the session ends.

## Temporary power modes

[PowerPolicy](../Sources/PowerKit/PowerPolicy.swift) defines the limit range, the adapter recovery level and the duration of a timed switch. The [controller](../Sources/PowerKit/Controller.swift) owns one optional temporary mode per helper session. It can hold either a battery override with an optional deadline or the thresholds saved for a top-up. The view model mirrors this state for display and reconciles it with the next reading.

- Charging requests and energy mode changes share one connection. The helper checks recovery on incoming requests and after 15 seconds of idle time. Losing the connection triggers up to three recovery attempts before exit.
- [SMCField](../Sources/PowerSystem/SMCField.swift) maps the logical adapter flag to a validated one-byte field. When both fields are idle, it selects CHIE. A missing CHIE permits CH0J, and an existing legacy override can still be cleared. A failed read or unknown encoding aborts selection. [MacHardware](../Sources/PowerSystem/MacHardware.swift) keeps the selection for the connection so that writes, verification and recovery use the same field.
- [PowerWriter](../Sources/PowerKit/PowerWriter.swift) requests the switch once. The helper samples the adapter flag and the macOS power source at 100 ms intervals for up to about four seconds. Two consecutive samples must agree on battery power. Failure triggers an attempt to re-enable the adapter, with monitoring retained if recovery fails. Enabling the adapter checks two consecutive readings of the flag alone because the cable may have been unplugged.
- Restoring saved thresholds depends only on valid threshold registers. Starting a battery override still requires readable controller settings, a connected adapter and a valid battery above the recovery level.
- A top-up ends at full charge, on cancellation or when the session closes. A new active limit takes precedence over the saved thresholds. Missing battery data also triggers recovery. No temporary state is persisted across restarts.

## Invariants

- [PanelWindow](../Sources/Ampause/Views/PanelWindow.swift) keeps the panel anchored at the top. Measure the content and resize the window within the same layout pass so expanding a row only moves the bottom edge.
- Never treat an accessory or UPS as the internal battery. Clear unavailable readings and suppress controls until valid data returns.
- Keep the 20% adapter recovery rule and limit validation in the model. UI checks are for feedback only.
- Keep the forecast calculation independent of the preference that displays it.
- Treat measured charging power and a newly accepted charging command as separate data. The slider and temporary top-up share one bounded wait for a fresh reading. Only the controller applies the restart threshold.
- Keep localized strings out of the model and helper. A controller failure travels as a typed error until the app presents it.
- Keep the established application bundle identifier when renaming the product. Existing preferences use that identifier.

[Scripts/check.sh](../Scripts/check.sh) checks dependency boundaries, runs [documentation checks](../Scripts/check_docs.py) and executes the test suite. [TestHardware](../Tests/AmpauseTests/Support/TestHardware.swift) simulates controller state, refusal and failed verification.
