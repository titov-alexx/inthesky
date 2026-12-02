# In The Sky

A macOS menu bar app, inspired by the iOS app [Overfly](https://apps.apple.com/us/app/overfly/id6825359269):
shows aircraft (and later satellites / planets) currently above you.

See [docs/RESEARCH.md](docs/RESEARCH.md) for the data-source analysis.

## Build and run (Xcode app bundle)

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
xcodegen generate
xcodebuild -project MenuBarApp.xcodeproj -scheme MenuBarApp -derivedDataPath build build
open "build/Build/Products/Debug/In The Sky.app"
```

or `open MenuBarApp.xcodeproj` and press Run. The app is sandboxed (network client + location) and
lives in the menu bar only (`LSUIElement`). macOS asks for location permission on first launch.
Without permission there is no hidden default: the app shows a setup screen with a shortcut to System Settings and a city search (manual place, saved between launches). Click the location label in the header any time to change it.

`swift run` still works for quick UI iteration but has no bundle, so no location prompt.

## Releasing (signed + notarized .dmg)

One-time setup, done by you (it involves your Apple account):

1. Create a **Developer ID Application** certificate: Xcode → Settings → Accounts → select your team →
   Manage Certificates → + → Developer ID Application. Check with `security find-identity -v -p codesigning`.
2. Create an app-specific password at appleid.apple.com, then store notary credentials in your keychain
   (nothing goes into the repo):

   ```bash
   xcrun notarytool store-credentials "inthesky-notary" --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
   ```

Then build a release:

```bash
TEAM_ID=YOUR_TEAM_ID scripts/release.sh     # universal build, sign, notarize, staple, dmg in dist/
scripts/release.sh --unsigned               # universal build + unsigned dmg, for testing only
```

Upload `dist/InTheSky-<version>.dmg` to a GitHub Release (don't commit binaries). Bump
`MARKETING_VERSION` in `project.yml` first.

## Planespotters contact

Planespotters rejects requests whose User-Agent has no contact. The app reads it from the build setting
`APP_CONTACT`, which you set in `Resources/Local.xcconfig` (git-ignored; see `Local.xcconfig.example`).
Without it the app falls back to the project URL (`fallbackContact` in `DetailsService.swift`). Don't commit your real contact.

## Status

- [x] Live aircraft from adsb.lol, polled every 8s while the popover is open
- [x] Distance, bearing, elevation angle ("look NE, 34° up")
- [x] Route, airline, aircraft type, operator, progress + rough ETA (adsbdb.com), tap a row to expand
- [x] Aircraft photos: Planespotters (needs a contact, see below), falling back to adsbdb / airport-data.com
- [x] Follow a flight: pin from expanded row, live ETA in menu bar, polls by hex every 15s even when popover is closed
- [x] Space tab: ISS, Tiangong, Hubble live position + visible passes for 7 days (CelesTrak TLEs, SatelliteKit SGP4)
- [x] Pass reminders: bell on each pass schedules a notification 5 min before
- [x] Starlink trains: newest launches from CelesTrak, only compact groups (8+ satellites within 20°) shown, 3-day passes
- [ ] Brightness estimate
- [ ] Moon, planets
