# Releasing Relay for macOS

Build on macOS with Xcode selected as the active developer directory. Release builds include arm64 and x86_64 for macOS 14 and later. Run all commands from the Relay source directory. The release scripts do not publish to GitHub.

## Local test build

```sh
./test.sh
./test-welcome.sh
./test-questions.sh
./test-studio.sh
./test-dock.sh
./test-signals.sh
./release.sh local
```

The local command creates a **LOCAL** disk image and a SHA-256 file in `dist/`. It signs the app ad hoc with the hardened runtime, mounts the disk image read-only, and checks both architectures, the signature and the Applications shortcut. This is for local testing only. Gatekeeper can block downloaded copies. Keep LOCAL images out of public releases.

## Apple setup on the signing Mac

1. Use an [Apple Developer ID Application certificate](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) and the matching private key in Keychain. Run `security find-identity -v -p codesigning` and copy the 40-character fingerprint beside **Developer ID Application**.
2. Run `xcrun notarytool store-credentials Relay` and enter the Apple credentials interactively. Verify with `xcrun notarytool history --keychain-profile Relay`. For another saved profile, set `RELAY_NOTARY_PROFILE` to its name.
3. Keep passwords, private keys, certificates and API keys outside the repository. The app uses no developer account credentials at runtime.

## Signed release

Update both version fields in `build.sh` and the README for a new version. Run tests from a clean checkout. Substitute the fingerprint below.

```sh
export RELAY_SIGN_ID="YOUR_40_CHARACTER_FINGERPRINT"
./release.sh public
```

This sends the signed app archive and then the signed disk image to [Apple for notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). It checks each submission for acceptance, prints the logs, staples both tickets, checks Gatekeeper and verifies the mounted image. Review any warnings. On failure, inspect the staging directory printed at startup and withhold the build. The public command requires the signing identity and Keychain profile. There is no fallback to ad hoc signing.

## Before publishing

- Check the exact new filename and its checksum with `cd dist` and `shasum -a 256 -c Relay-0.7.1-universal.dmg.sha256`. Verify that the release command succeeded for this version. An earlier run can leave older files in the same directory.
- Download-test a quarantined copy on a clean Mac. Drag Relay to Applications, eject the image and open Relay. Test discovery with no providers, with existing sessions and with each optional approval connection. Check first launch, relaunch, terminal focus, removing hooks and the floating dock. Test both Apple silicon and Intel before claiming hardware coverage.
- Publish only the source tree and, as release assets, the verified public DMG and checksum. Exclude test output, local builds, session data, configuration backups and signing material. Review asset redistribution rights and select a license before inviting reuse.
