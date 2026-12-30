# CannonSiege (CannonPhysicsGame)

[![iOS CI](https://github.com/jastill/CannonPhysicsGame/actions/workflows/ci.yml/badge.svg)](https://github.com/jastill/CannonPhysicsGame/actions/workflows/ci.yml)
[![release](https://github.com/jastill/CannonPhysicsGame/actions/workflows/release.yml/badge.svg)](https://github.com/jastill/CannonPhysicsGame/actions/workflows/release.yml)

**CannonSiege** is an educational 3D iOS artillery physics game built with **SwiftUI** and **SceneKit**. Aim a wheeled siege cannon from a forward-looking gunner view, fire cannonballs with real aerodynamics and rigid-body physics at medieval castles and forts held together by gravity, friction, and articulated multi-link chains, and inspect live **stress ($\sigma$)**, **strain ($\varepsilon$)**, **friction**, **impact impulse**, **brittleness**, and **chain tension** on every block.

## Quick Start

```bash
git clone https://github.com/jastill/CannonPhysicsGame.git
cd CannonPhysicsGame
brew install xcodegen   # if not already installed
xcodegen generate
open CannonSiege.xcodeproj
```

Run `xcodegen generate` again after pulling changes to `project.yml` or after adding, removing, or renaming source files. Make project setting changes in `project.yml`, not in Xcode.

Run the tests from Xcode (`⌘U`), or from the command line:

```bash
xcodebuild test -project CannonSiege.xcodeproj -scheme CannonSiege \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Deploying to TestFlight & the App Store

The bundle ID is `mobi.astill.games.cannonsiege` and the Apple Team ID is `UV3Y7CGZ92`. Never change the bundle ID, team, or signing settings unless migrating the app record.

### One-time setup (3 secrets — same App Store Connect API key as `LicensePlateTracker`)

1. **Create the app in App Store Connect** (if not created yet):
   - Register Bundle ID `mobi.astill.games.cannonsiege` at <https://developer.apple.com/account/resources/identifiers/list> (App IDs → `+` → App).
   - Create the matching app record at <https://appstoreconnect.apple.com> (**Apps → `+` → New App**).
2. **Add the three repository secrets** in **Settings → Secrets and variables → Actions** (or via `gh secret set`):

| Secret | Value |
|---|---|
| `APPSTORE_API_KEY_P8` | The full text contents of your `AuthKey_<ID>.p8` file (Admin role) |
| `APPSTORE_API_KEY_ID` | The Key ID (e.g. `ABC123DEF4`) |
| `APPSTORE_API_ISSUER_ID` | The Issuer ID UUID shown above the keys list |

No `.p12` certificate or `.mobileprovision` file is needed—Xcode cloud-signs automatically during `-exportArchive` using your API key.

### Uploading a new build

1. **Bump the version** in `project.yml`:
   - Set `MARKETING_VERSION` (e.g. `"1.0.0"` → `"1.0.1"`).
   - Increment `CURRENT_PROJECT_VERSION` (e.g. `"1"` → `"2"`). Every TestFlight upload needs a new build number.
2. **Test the release pipeline (optional)**: open **Actions → release → Run workflow** to verify archiving and cloud signing without uploading.
3. **Merge and tag**: merge your branch into `main`, then create and push a version tag matching `MARKETING_VERSION`:

```bash
git checkout main && git pull
git tag -a v1.0.0 -m "Version 1.0.0"
git push origin v1.0.0
```

Pushing `v1.0.0` runs [`.github/workflows/release.yml`](.github/workflows/release.yml), which archives, signs, and uploads the build straight to **App Store Connect → TestFlight**. It never submits the build for App Review automatically.

### Support and privacy pages

The overview/support page ([`docs/index.html`](docs/index.html)) and privacy policy ([`docs/privacy.html`](docs/privacy.html)) are served by GitHub Pages directly from `main` → `/docs`:

- **Support & Marketing URL**: <https://jastill.github.io/CannonPhysicsGame/>
- **Privacy Policy URL**: <https://jastill.github.io/CannonPhysicsGame/privacy.html>

## Documentation

- [Physics & Structural Mechanics Model](docs/PHYSICS_MODEL.md)
- [App Store Connect Listing Copy](docs/app-store.md)
- [TestFlight & App Store Setup Guide](docs/TESTFLIGHT_APPSTORE_SETUP.md)
- [CI/CD Pipelines Guide](docs/CI_CD.md)
- [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
