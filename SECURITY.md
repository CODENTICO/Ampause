# Security and privacy

[Report a vulnerability privately](https://github.com/CODENTICO/Ampause/security/advisories/new). Include the Ampause version, steps to reproduce the issue and the impact. Omit passwords, account details, serial numbers and raw system reports.

## Data on your Mac

Ampause reads the power source, battery health and Mac model locally. It keeps preferences on your Mac and discards raw system reports after reading them. The app has no network client or analytics. Review any diagnostic output before sharing it.

## Administrator access

macOS handles authentication when Ampause starts its temporary helper. The helper accepts predefined power commands through a local connection and checks the requested setting against the hardware. When the connection closes, it attempts to restore temporary settings.

Ampause relies on undocumented power controls. After an interrupted change or a firmware update, check the power source and charge limit.

## Download integrity

Download the DMG and its matching `.sha256` file from the [same release](https://github.com/CODENTICO/Ampause/releases/latest). In Terminal, run `shasum -a 256 -c` followed by the checksum filename in the directory containing both files. If verification fails, discard the download.

The app and helper use ad hoc signatures. The DMG is unsigned and Apple has not notarized the app. The checksum verifies file integrity only. It cannot confirm the publisher’s identity.
