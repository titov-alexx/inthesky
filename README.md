<div align="center">

<img src="Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png" width="140" alt="In The Sky app icon">

# In The Sky

**See what's flying over your head, right from the macOS menu bar.**

[![Platform](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)](#install)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Release](https://img.shields.io/github/v/release/titov-alexx/inthesky)](https://github.com/titov-alexx/inthesky/releases)

<img src="assets/aircraft.png" width="420" alt="Aircraft tab showing flights above you">

</div>

---

## Features

### ✈️ Aircraft

- **Live traffic** above you from [adsb.fi](https://adsb.fi) (with [adsb.lol](https://adsb.lol) as a fallback), refreshed every 8 s while the popover is open.
- **Where to look**: distance, bearing and elevation angle, e.g. *"look NE, 34° up"*.
- **Flight details**: route, airline, aircraft type, operator, progress and a rough ETA (straight-line distance and ground speed, so approximate). Click a row to expand it.
- **Photos** of the actual airframe from Planespotters, with fallbacks.
- **Follow a flight**: pin it and its callsign and ETA live in your menu bar, updating even when the popover is closed.

<div align="center">
<img src="assets/aircraft-detail.png" width="380" alt="Expanded aircraft card with photo and route">
</div>

### 🛰️ Space

- **ISS, Tiangong and Hubble**: live position plus visible passes for the next 7 days.
- **Starlink trains**: fresh launches that are still bunched up, with 3-day pass predictions.
- **Pass reminders**: tap the bell on a pass and get a notification 5 minutes before.
- A pass counts as *visible* when the satellite is at least 10° up, sunlit, and the sun is more than 6° below your horizon.

<div align="center">
<img src="assets/space.png" width="380" alt="Space tab with ISS passes">
</div>

### 🔒 Privacy

No account, no API keys, no analytics. Your location comes from macOS (or a city you pick). It goes to the aircraft APIs below to look up traffic near you, and to Apple's geocoder to show your city's name.

---

## Install

Needs macOS 13 or newer (Apple silicon or Intel).

1. Download the latest `InTheSky-<version>.dmg` from the [Releases page](https://github.com/titov-alexx/inthesky/releases).
2. Drag **In The Sky** to Applications and launch it.
3. Allow location access when macOS asks, or pick a city by clicking the location label in the popover header.

---

## Build from source

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

Install XcodeGen:

```bash
brew install xcodegen
```

Clone the repo:

```bash
git clone https://github.com/titov-alexx/inthesky.git
```

```bash
cd inthesky
```

Optional: set your Planespotters contact (see [Configuration](#configuration)):

```bash
echo "APP_CONTACT=https://github.com/your-name/your-repo" > .env
```

Generate the Xcode project:

```bash
scripts/generate.sh
```

Build:

```bash
xcodebuild -project MenuBarApp.xcodeproj -scheme MenuBarApp -derivedDataPath build build
```

Run:

```bash
open build/Build/Products/Debug/InTheSky.app
```

You can also open `MenuBarApp.xcodeproj` and press Run. Use `scripts/generate.sh` instead of a bare `xcodegen generate`, and run it again after adding Swift files or changing `.env`.

### Configuration

- **Planespotters contact (`.env`):** the [Planespotters API](https://www.planespotters.net/photos/api) rejects requests that don't carry a way to contact the app's author. If you fork or build your own copy, put your own project URL or email in `APP_CONTACT` in a local `.env` file (git-ignored). Without it the app still works but skips Planespotters and uses the fallback photo source, where one exists.
- **Name and bundle ID:** to publish your own build, change `APP_NAME`, `PRODUCT_FILE` (no spaces) and `BUNDLE_ID` in [`Resources/Base.xcconfig`](Resources/Base.xcconfig).

The data APIs are free and volunteer-run, so please keep the polling intervals as they are.

---

## Data sources

| What | Source |
| --- | --- |
| Live aircraft | [adsb.fi](https://adsb.fi) open data, fallback [adsb.lol](https://adsb.lol) |
| Routes and aircraft types | [adsbdb.com](https://www.adsbdb.com) |
| Aircraft photos | [Planespotters.net](https://www.planespotters.net) (fallback: adsbdb / airport-data.com) |
| Satellite orbits (TLEs) | [CelesTrak](https://celestrak.org) |
| Orbit propagation | [SatelliteKit](https://github.com/gavineadie/SatelliteKit) (SGP4) |

## License

[MIT](LICENSE) © Oleksii Titov. The data providers above have their own terms of use, for example adsb.fi data is for personal, non-commercial use only. Inspired by the iOS app [Overfly](https://apps.apple.com/us/app/overfly/id6825359269).

## Release

You need a **Developer ID Application** certificate and notarytool credentials stored in your keychain:

```bash
xcrun notarytool store-credentials "inthesky-notary" --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
```

Universal build, sign, notarize, staple, and a dmg in `dist/`:

```bash
TEAM_ID=YOUR_TEAM_ID scripts/release.sh
```

Unsigned dmg, for testing only:

```bash
scripts/release.sh --unsigned
```

Bump `MARKETING_VERSION` in `project.yml` first, then attach `dist/InTheSky-<version>.dmg` to a GitHub Release. Never commit binaries.
