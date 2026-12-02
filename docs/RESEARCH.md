# Overfly: data source analysis

Source: App Store listing (id6825359269), developer "Nash Ravindran", v1.1, iOS 17+, free,
"No account, no ads, no tracking". No network inspection was done; providers below are inferences.

## Features and likely sources

| Feature | Probable source | Mac feasible |
|---|---|---|
| Live aircraft near you | Community ADS-B aggregator: adsb.lol, airplanes.live, adsb.fi, OpenSky | Yes, plain HTTPS/JSON |
| Airline, flight no., route, ETA | Callsign route lookup: adsb.lol routeset, adsbdb.com, hexdb.io | Yes |
| Type, registration, age, serial, engines | Registration DB by ICAO hex: adsbdb.com, tar1090-db, OpenSky aircraft DB | Yes (cache/bundle) |
| Aircraft photos | Planespotters.net public API (named in listing) | Yes, attribution required |
| Path history, altitude/speed charts | Aggregator trace data or self-recorded polls | Yes |
| ISS, Tiangong, Hubble, Starlink, pass predictions | CelesTrak TLEs + local SGP4 | Yes |
| Moon, planets | Local ephemeris math | Yes |
| Location | Core Location | Yes (entitlement + prompt; Wi-Fi accuracy on Macs) |
| Pass reminder | UserNotifications | Yes |
| Lock Screen / Dynamic Island live flight | ActivityKit | No. Use menu bar ETA / widget |

## API probe results (2026-12-02)

- `https://api.adsb.lol/v2/point/{lat}/{lon}/{radius_nm}`: works, keyless, readsb JSON (`ac[]`).
- `https://api.airplanes.live/v2/point/...`: now returns an error demanding contact by email. Not usable keyless.

## Mac concerns

- Macs often lack GPS; allow manual location override.
- Volunteer-run APIs: poll only while UI is visible, cache lookups, send a descriptive User-Agent.
- Put the aircraft source behind a protocol and add fallback providers.
- Sandbox entitlements: network.client, location.
