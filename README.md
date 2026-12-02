<div align="center">

# ✈️ In The Sky

**See what's flying over your head, right from the macOS menu bar.**

Live aircraft, the ISS, Tiangong, Hubble and Starlink trains, with look-direction hints and pass reminders.

[![Platform](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)](#requirements)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange?logo=swift)](#build-from-source)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Release](https://img.shields.io/github/v/release/titov-alexx/inthesky)](https://github.com/titov-alexx/inthesky/releases)

<img src="docs/screenshots/aircraft.png" width="420" alt="Aircraft tab showing flights above you">

</div>

---

## Features

### ✈️ Aircraft

- **Live traffic** above you from [adsb.lol](https://adsb.lol), refreshed every 8 s while the popover is open.
- **Where to look**: distance, bearing and elevation angle, e.g. *"look NE, 34° up"*.
- **Flight details**: route, airline, aircraft type, operator, progress and a rough ETA. Click a row to expand it.
- **Photos** of the actual airframe from Planespotters, with fallbacks.
- **Follow a flight**: pin it and its callsign and ETA live in your menu bar, updating even when the popover is closed.

<div align="center">
<img src="docs/screenshots/aircraft-detail.png" width="380" alt="Expanded aircraft card with photo and route">
<img src="docs/screenshots/follow.png" width="380" alt="A followed flight with live ETA in the menu bar">
</div>

### 🛰️ Space

- **ISS, Tiangong and Hubble**: live position plus visible passes for the next 7 days.
- **Starlink trains**: fresh launches that are still bunched up, with 3-day pass predictions.
- **Pass reminders**: tap the bell on a pass and get a notification 5 minutes before.
- A pass counts as *visible* when the satellite is at least 10° up, sunlit, and the sun is more than 6° below your horizon.

<div align="center">
<img src="docs/screenshots/space.png" width="380" alt="Space tab with ISS passes">
<img src="docs/screenshots/starlink.png" width="380" alt="Starlink train passes">
</div>

### 🔒 Privacy

- Lives only in the menu bar (no Dock icon) and is sandboxed.
- No account, no API keys, no analytics. Your coordinates are sent only to the free aircraft APIs listed below, to look up traffic near you.
- Location comes from macOS, or you can search for a city manually. There is no hidden default location.

---

## Install

1. Download the latest `InTheSky-<version>.dmg` from the [Releases page](https://github.com/titov-alexx/inthesky/releases).
2. Drag **In The Sky** to Applications and launch it.
3. Allow location access when macOS asks, or pick a city by clicking the location label in the popover header.

The release builds are signed and notarized.

### Requirements

- macOS 13 Ventura or newer
- Apple silicon or Intel (universal build)

---

## Build from source

You need Xcode (with the macOS SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/titov-alexx/inthesky.git
cd inthesky
scripts/generate.sh             # generates MenuBarApp.xcodeproj from project.yml
xcodebuild -project MenuBarApp.xcodeproj -scheme MenuBarApp -derivedDataPath build build
open "build/Build/Products/Debug/In The Sky.app"
```

You can also run `open MenuBarApp.xcodeproj` and press Run.

> **Tip:** always use `scripts/generate.sh`, not a bare `xcodegen generate`. The script injects your `.env` values into the project. After adding or removing Swift files, run it again.

`swift run` works for quick UI iteration, but without an app bundle there is no location prompt and no notifications.

### Make it your own (forks, please read)

#### Planespotters contact (`.env`)

The [Planespotters photo API](https://www.planespotters.net/photos/api) rejects requests whose `User-Agent` has no way to contact the app's author, so aircraft photos won't load without one. If you fork or build your own copy, **use your own contact**, not mine:

1. Open [`.env`](.env) in the repo root and set `APP_CONTACT` to your project URL or an email address:

   ```bash
   APP_CONTACT=https://github.com/your-name/your-repo
   # or
   APP_CONTACT=you@example.com
   ```

   No quotes or spaces needed. A repo URL is the safest choice if you don't want your email baked into a binary you distribute.

2. Regenerate the project and rebuild so the value is baked into the app:

   ```bash
   scripts/generate.sh
   xcodebuild -project MenuBarApp.xcodeproj -scheme MenuBarApp -derivedDataPath build build
   ```

The value ends up in `Info.plist` as `PlanespottersContact` and is sent as `InTheSky/<version> (+<contact>)` with each photo request. `.env` is committed, so keep secrets out of it. If it is missing or `APP_CONTACT` is empty, the app falls back to the original project's URL (`fallbackContact` in [`DetailsService.swift`](Sources/MenuBarApp/DetailsService.swift)), which is fine for local testing but not for a build you distribute.

> Changing `.env` has no effect until you run `scripts/generate.sh` again. Don't edit the built app's `Info.plist` by hand: that breaks its code signature.

#### Name and bundle ID

Also change the identity of your build in [`Resources/Base.xcconfig`](Resources/Base.xcconfig): `APP_NAME` and `BUNDLE_ID`. These are the only places the display name and bundle ID are defined.

The data APIs are free and volunteer-run, so please be gentle: keep the polling intervals as they are and keep the descriptive User-Agent.

### Project layout

```
Sources/MenuBarApp/
  AppMain.swift          MenuBarExtra, tabs, rows, detail and follow cards
  SkyModel.swift         polls nearby aircraft while the popover is open
  ADSBClient.swift       adsb.lol client (AircraftProvider)
  DetailsService.swift   route / aircraft / photo lookups with caching
  FollowModel.swift      followed flight, menu bar label, persistence
  SatelliteModel.swift   CelesTrak TLEs, SGP4, pass prediction, Starlink trains
  Reminders.swift        pass notifications
  LocationService.swift  Core Location + manual city search
  Geo.swift              distance, bearing, elevation maths
Resources/               entitlements, Base.xcconfig (name, bundle ID, version)
scripts/                 generate.sh, release.sh
docs/RESEARCH.md         analysis of data sources
```

### Releasing (maintainers)

You need a **Developer ID Application** certificate and notarytool credentials stored in your keychain:

```bash
xcrun notarytool store-credentials "inthesky-notary" --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
```

```bash
TEAM_ID=YOUR_TEAM_ID scripts/release.sh   # universal build, sign, notarize, staple, dmg in dist/
scripts/release.sh --unsigned             # unsigned dmg, for testing only
```

Bump `MARKETING_VERSION` in `project.yml` first, then attach `dist/InTheSky-<version>.dmg` to a GitHub Release. Never commit binaries.

---

## Data sources

| What | Source |
| --- | --- |
| Live aircraft | [adsb.lol](https://adsb.lol) |
| Routes and aircraft types | [adsbdb.com](https://www.adsbdb.com) |
| Aircraft photos | [Planespotters.net](https://www.planespotters.net) (fallback: adsbdb / airport-data.com) |
| Satellite orbits (TLEs) | [CelesTrak](https://celestrak.org) |
| Orbit propagation | [SatelliteKit](https://github.com/gavineadie/SatelliteKit) (SGP4) |

ETA and progress use straight-line distance and ground speed, so treat them as estimates. More detail in [docs/RESEARCH.md](docs/RESEARCH.md).

## Roadmap

- [x] Live aircraft with routes, photos and following
- [x] ISS, Tiangong, Hubble passes and reminders
- [x] Starlink trains
- [ ] Brightness estimate for passes
- [ ] Moon and planets

## License

[MIT](LICENSE) © Oleksii Titov. The data providers above have their own terms of use.

## Acknowledgements

Inspired by the iOS app [Overfly](https://apps.apple.com/us/app/overfly/id6825359269). Thanks to the volunteers behind adsb.lol, adsbdb, CelesTrak and Planespotters.
