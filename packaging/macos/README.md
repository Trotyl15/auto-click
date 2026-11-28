# Standalone macOS app

Builds an Apple Silicon `.app` and `.dmg` for macOS 13 or later.
The Go backend links OpenCV 4.12 statically.
The AppKit launcher provides folder selection, an interval, Start/Stop,
and permission instructions.
Recipients do not install Go, Homebrew, or OpenCV.

## Build

On an Apple Silicon Mac with Apple's Command Line Tools:

```sh
brew install go cmake pkgconf
bash packaging/macos/build.sh
```

The first build downloads and compiles OpenCV and Go dependencies.
Build dependencies stay in `.build/` apart from the installed build tools.
The DMG and its SHA-256 checksum are written to `dist/`.
Remove `.build/dmg-stage` before a subsequent build.
The packaging script rejects dependencies outside macOS system libraries.

The app icon is generated from `AutoClick.svg` during the build.
The native AppKit renderer creates all standard icon sizes with transparent
corners, and `iconutil` assembles them into the bundled `.icns` file.

Install the app by dragging it to Applications.
Choose a folder containing your own PNG/JPEG templates,
grant Accessibility and Screen Recording access,
then restart the app and click Start.
The original algorithm assumes a Retina (2×) display.
Stop or quit the app to stop its worker process.

## Signing for public downloads

The default build is ad-hoc signed for local testing.
Downloaded copies can trigger Gatekeeper's unidentified-developer warning.
A DMG alone does not remove that warning or the required privacy permissions.

For public distribution, obtain an Apple Developer ID Application certificate
and store notarization credentials in a `notarytool` keychain profile.
With the identity and profile already configured:

```sh
SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' \
NOTARY_PROFILE='your-notarytool-profile' \
bash packaging/macos/build.sh
```

This signs the worker and app with hardened runtime,
notarizes and staples the app, then creates, signs, notarizes,
and staples the DMG.
The script does not create or upload a GitHub release.

## Smoke check without clicking

After building, use the bundled backend to load example templates:

```sh
'.build/dmg-stage/Auto Click.app/Contents/MacOS/auto-click' --check --images "$PWD/img"
```

This checks dependency loading and image decoding without screen capture
or mouse input.
Actual capture and clicking require a separate interactive check after
granting the macOS permissions.
