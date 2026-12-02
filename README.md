<p align="center">
  <img src="assets/icon.png" width="160" alt="In The Sky app icon">
</p>

<p align="center">
  <a href="https://github.com/titov-alexx/inthesky/releases"><img src="https://img.shields.io/github/v/release/titov-alexx/inthesky" alt="Release"></a>
  <a href="#install"><img src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple" alt="Platform: macOS 13+"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
  <a href="https://github.com/titov-alexx/inthesky/releases/latest"><img src="https://img.shields.io/badge/Download_for_macOS-2b3137?style=flat&logo=apple&logoColor=white" alt="Download for macOS"></a>
</p>

# In The Sky

Live flights and satellites above you, in your macOS menu bar.

<!-- The link opens the full-size image. -->
<a href="https://raw.githubusercontent.com/titov-alexx/inthesky/main/assets/hero-dark.jpg">
  <img src="assets/hero-dark.jpg" alt="In The Sky: the list of flights above you, a flight's details and the Space tab">
</a>

## Features

**Aircraft**

- Live traffic above you, refreshed every few seconds while the popover is open. A small dot next to the menu bar plane tells you when at least one flight is in your scan radius, checked once a minute in the background. A followed flight keeps updating in the menu bar.
- Click a flight for its route, airline, photo, speed, altitude and a rough ETA.
- Distance and direction in plain words: "18 km · North", "West, low in the sky".
- Follow a flight: pin it and its route and ETA stay in your menu bar, even with the popover closed.
- Choose how far to look, from 25 to 200 km.

**Space**

- The ISS, Tiangong and Hubble: where they are right now, and when you can see them next.
- Pass predictions for the next 7 days, with a reminder 5 minutes before.
- Starlink trains after fresh launches.

**Private by design.** No account, no API keys, no analytics.

<details>
<summary><b>How it works</b></summary>

<br>

- **Traffic** comes from open ADS-B data. Routes and aircraft details are looked up by callsign, and photos come from Planespotters.
- **Routes can be wrong or missing.** The route database is free and matches by callsign, so a few flights, notably letter-suffix callsigns from some low-cost airlines, show another flight's route or none.
- **ETA** is the straight-line distance to the destination at the current ground speed, so it is approximate.
- **A pass counts as visible** when the satellite is at least 10° up, sunlit, and the sun is more than 6° below your horizon.
- **Your location** comes from macOS (or a city you pick). It goes to the aircraft APIs to look up traffic near you, and to Apple's geocoder and map search to show your city's name and suggest places.

| What | Source |
| --- | --- |
| Live aircraft | [adsb.fi](https://adsb.fi) open data, fallback [adsb.lol](https://adsb.lol) |
| Routes and aircraft types | [adsbdb.com](https://www.adsbdb.com) |
| Aircraft photos | [Planespotters.net](https://www.planespotters.net) (fallback: adsbdb / airport-data.com) |
| Satellite orbits (TLEs) | [CelesTrak](https://celestrak.org) |
| Satellite photos and descriptions | [Wikipedia](https://en.wikipedia.org) |
| Orbit propagation | [SatelliteKit](https://github.com/gavineadie/SatelliteKit) (SGP4) |

</details>

## Install

Needs macOS 13 or newer (Apple silicon or Intel).

1. Download the latest `InTheSky-<version>.dmg` from the [Releases page](https://github.com/titov-alexx/inthesky/releases).
2. Drag **In The Sky** to Applications and launch it.
3. Allow location access when macOS asks, or pick a city by clicking the location label in the popover header.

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

## License

[MIT](LICENSE) © Oleksii Titov. The data providers above have their own terms of use, for example adsb.fi data is for personal, non-commercial use only. Inspired by the iOS app [Overfly](https://apps.apple.com/us/app/overfly/id6825359269).

<details>
<summary><b>Release (maintainers)</b></summary>

<br>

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

</details>
