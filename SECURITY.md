# Security and privacy

[Report a vulnerability privately](https://github.com/CODENTICO/Ampause/security/advisories/new). Include the Ampause version, steps to reproduce the issue and the impact. Omit passwords, account details, serial numbers and raw system reports.

## Data on your Mac

Battery history is enabled by default. While running, Ampause records charge level, power source, system power usage, battery power and charge limit locally, plus daily maximum capacity, cycle count and battery condition when available. It keeps these readings in the Ampause folder in Application Support until you clear them. In **Settings → Statistics**, turn off recording to pause collection or clear the history to delete stored readings.

Ampause reads the power source, battery health and Mac model locally. It keeps preferences on your Mac and discards raw system reports after reading them. The app has no analytics. By default it checks the public CODENTICO/Ampause release on GitHub daily. You can turn automatic checks off. A manual check also contacts GitHub. These requests expose normal network metadata such as your IP address. Ampause sends no battery data, identifiers or preferences. The app downloads a signed update manifest when a newer release exists and requests its DMG only after confirmation. Review any diagnostic output before sharing it.

## Administrator access

macOS handles authentication when Ampause starts its temporary helper. The helper accepts predefined power commands through a local connection and checks the requested setting against the hardware. When the connection closes, it attempts to restore temporary settings.

Ampause relies on undocumented power controls. After an interrupted change or a firmware update, check the power source and charge limit.

## Download integrity

Download the DMG and its matching `.sha256` file from the [same release](https://github.com/CODENTICO/Ampause/releases/latest). In Terminal, run `shasum -a 256 -c` followed by the checksum filename in the directory containing both files. If verification fails, discard the download.

The app and helper use ad hoc signatures. The running app checks the helper against a SHA-256 digest embedded at build time. After authorization, a shell script checks the digest and signature of a private, root-owned copy before running it. This protects the running app against substitution of its helper during authorization. It cannot establish trust in an entire app replaced before launch. The DMG is unsigned and Apple has not notarized the app. The checksum verifies file integrity only. It cannot confirm the publisher’s identity.


## In-app updates

Starting with 1.11.0, Ampause checks the Ed25519 signature on the manifest using its embedded public key. The signature covers the version, release notes and SHA-256 digest of the disk image. The app rejects mismatched versions and verifies the disk image before mounting it read-only. It checks the bundle and its nested helper before replacing a writable installation. The privileged helper has no role in installation.

This signature establishes continuity with the key in the installed app. It does not replace Apple Developer ID signing or notarization. macOS can still block a launch. Install the initial copy from a trusted source.
