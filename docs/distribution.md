# Building and distributing Roast

Use a Mac with macOS 14 or later and current Apple command line developer tools. No third-party Swift packages are required.

## Local development

Run `./roast.sh` to build Roast.app for this Mac. The build reads `MAC_SIGNING_IDENTITY` or a local identity label in `~/.config/mac-apps/signing-identity`. Without either, the build uses an ad hoc signature. Keep signing keys in Keychain. Reusing the same signing identity helps preserve Accessibility approvals across builds.

Run `./test.sh` for session logic. Run `./check-center.sh` in an interactive macOS session for combined app checks. The latter uses a separate test bundle and samples local process and network activity. Set `ACTIVITY_LIFECYCLE=1` to include sampling pause and resume checks.

To regenerate the app icon from its vector drawing run

```sh
swift Artwork/Icon.swift
iconutil -c icns .build/Roast.iconset -o Artwork/Roast.icns
cp .build/Roast.iconset/icon_128x128@2x.png Artwork/Roast.png
```

## Universal preview

Run `./package.sh` to build optimized arm64 and x86_64 binaries, merge them, sign ad hoc, and verify both the bundle and its extracted ZIP. The ZIP and SHA-256 checksum appear in `dist/`. This leaves the development app and local signing identity alone.

GitHub Actions can run the preview workflow manually or on a version tag beginning with `v`. The workflow uploads build artifacts for testers and does not publish a release. A downloaded preview may be blocked by Gatekeeper.

## Public release

1. Set the version and build number in Info.plist. Run the tests and confirm both architectures on supported Macs.
2. Install a valid Developer ID Application identity in Keychain and configure an Apple notarytool Keychain profile. Follow [Apple’s notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
3. Set `DEVELOPER_ID_APPLICATION` to the identity name and `NOTARY_PROFILE` to the saved profile name. Never commit credentials or private keys.
4. Run `./package.sh --release`. This explicitly submits the signed app to Apple, waits for notarization, staples the ticket, validates it and checks Gatekeeper before producing the release archive.
5. Attach the verified release ZIP and its checksum from `dist/` to a GitHub Release. Test a fresh download on a separate Mac. Users can verify the ZIP with `shasum -a 256 -c *.zip.sha256` in a folder containing just that ZIP and checksum.

The source archive from GitHub contains source and build scripts. The release ZIP contains the compiled app.
