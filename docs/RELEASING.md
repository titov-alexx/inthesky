# Releasing

You need a **Developer ID Application** certificate and notarytool credentials stored in your keychain:

```bash
xcrun notarytool store-credentials "inthesky-notary" --apple-id YOUR_APPLE_ID --team-id YOUR_TEAM_ID
```

```bash
TEAM_ID=YOUR_TEAM_ID scripts/release.sh   # universal build, sign, notarize, staple, dmg in dist/
scripts/release.sh --unsigned             # unsigned dmg, for testing only
```

Bump `MARKETING_VERSION` in `project.yml` first, then attach `dist/InTheSky-<version>.dmg` to a GitHub Release. Never commit binaries.
