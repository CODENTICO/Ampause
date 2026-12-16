# Security

Ampause uses a temporary privileged helper. Review changes to authorization, the helper, command validation, local communication and controller writes carefully.

Energy mode requests identify one power source and one supported mode. The helper validates them against current system capabilities and runs the system `pmset` executable with fixed arguments for battery or adapter. The caller cannot supply a path, shell script or other power settings. The helper checks the resulting profile before reporting success.

The helper and app exchange one-byte requests and replies through a local Unix socket. The app checks the helper’s user ID. The helper checks the app’s user ID and process ID. The socket path is removed after connection setup. Closing the connection ends the session and triggers an attempt to restore temporary settings.

Install Ampause in Applications and keep its files protected from untrusted changes. The preflight integrity check and file permissions are separate safeguards. The app uses undocumented controller interfaces, so check the power source and limit after interrupted changes or firmware updates.

## Reporting a vulnerability

Please use **Security → Report a vulnerability** in [CODENTICO/Ampause](https://github.com/CODENTICO/Ampause/security) if available. If private reporting is unavailable, open an issue asking [inkhex](https://github.com/inkhex) for a private contact channel. Keep vulnerability details out of the public issue.

Include the app version, macOS version, Mac model family and a short description of the impact. Do not send passwords, account details, device serial numbers, full system reports or session identifiers.

## Distribution

`Ampause.app` and its `PowerControl` helper have ad hoc signatures. The DMG is unsigned and the release has no Apple notarization. The published SHA-256 file helps detect a damaged download. A verified Git commit authenticates the signed source revision. It does not authenticate a downloaded DMG. Review the [build process](Docs/Releasing.md) before approving any privileged operation.

## Local data and verification

Ampause uses local power readings. It has no application network client, analytics SDK or password store. The system profiler runs locally. The app extracts battery health or the model name in memory and discards the raw output. The optional status command prints current power readings to the invoking terminal. Review that output before sharing it.

Before requesting administrator approval, Ampause checks the integrity of its signed bundle and nested helper. You can run `./Ampause.app/Contents/MacOS/Ampause --verify-bundle` without requesting privileges. Successful verification is silent. The check cannot authenticate the publisher of an ad hoc signed build.
