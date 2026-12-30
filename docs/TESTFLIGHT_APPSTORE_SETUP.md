# TestFlight & App Store Connect Setup

This repo uses the exact same **3-secret Xcode Cloud Signing** release pipeline as `LicensePlateTracker` (`.github/workflows/release.yml` + `.github/ExportOptions.plist`). No `.p12` certificates or manual provisioning profiles are required.

---

## One-Time Setup (5 Minutes)

### 1. Register the App ID & Create the App Record
1. Go to **Apple Developer → Identifiers** (<https://developer.apple.com/account/resources/identifiers/list>):
   - Click **+**, choose **App IDs → App**, enter Bundle ID **`mobi.astill.games.cannonsiege`**, and save.
2. Go to **App Store Connect → Apps** (<https://appstoreconnect.apple.com>):
   - Click **+ → New App**, pick **iOS**, select Bundle ID **`mobi.astill.games.cannonsiege`**, and create the app record.
   - Paste the listing fields and URLs from [`docs/app-store.md`](app-store.md):
     - **Support & Marketing URL**: `https://jastill.github.io/CannonPhysicsGame/`
     - **Privacy Policy URL**: `https://jastill.github.io/CannonPhysicsGame/privacy.html`

### 2. Add the 3 Repository Secrets (reuse your existing API key!)
Use the exact same App Store Connect API key (**Admin** role, from **App Store Connect → Users and Access → Integrations → Team Keys**) that you use in `LicensePlateTracker`:

| Secret Name | What to paste |
|---|---|
| `APPSTORE_API_KEY_P8` | Raw text contents of `AuthKey_<KEY_ID>.p8` (including `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----`) |
| `APPSTORE_API_KEY_ID` | Your 10-character Key ID |
| `APPSTORE_API_ISSUER_ID` | Your Issuer ID UUID (shown above the keys list) |

You can set them in **GitHub → Settings → Secrets and variables → Actions**, or run these 3 commands from your terminal:

```bash
gh secret set APPSTORE_API_KEY_ID --repo jastill/CannonPhysicsGame --body "YOUR_KEY_ID"
gh secret set APPSTORE_API_ISSUER_ID --repo jastill/CannonPhysicsGame --body "YOUR_ISSUER_UUID"
gh secret set APPSTORE_API_KEY_P8 --repo jastill/CannonPhysicsGame < /path/to/AuthKey_YOUR_KEY_ID.p8
```

---

## Testing & Uploading to TestFlight

### Dry-Run Test (Archive + Cloud Sign, No Upload)
1. Go to **GitHub → Actions → `release` → Run workflow** (on `main`).
2. Wait for the job to go green—this proves your 3 secrets, Team ID (`UV3Y7CGZ92`), Bundle ID (`mobi.astill.games.cannonsiege`), and Apple Cloud Signing all work end-to-end without uploading a build.

### Push a Build to TestFlight
1. Confirm `MARKETING_VERSION` (e.g. `"1.0.0"`) and `CURRENT_PROJECT_VERSION` (e.g. `"1"`) in `project.yml` (increment `CURRENT_PROJECT_VERSION` on every upload).
2. Merge to `main`, then create and push a matching `v<MARKETING_VERSION>` tag:

```bash
git checkout main && git pull
git tag -a v1.0.0 -m "Version 1.0.0"
git push origin v1.0.0
```

3. GitHub Actions automatically archives, signs, and uploads the build to **App Store Connect → TestFlight**. Processing takes ~5–10 minutes, and Apple emails you when the build is ready to test.
4. Because `ITSAppUsesNonExemptEncryption = NO` is set in `project.yml`, TestFlight skips the manual encryption compliance prompt automatically.

### Local Fallback (Xcode Organizer)
If you ever prefer to upload from your Mac:
```bash
xcodegen generate && open CannonSiege.xcodeproj
```
Choose **Any iOS Device (arm64)** → **Product → Archive** → **Distribute App → App Store Connect → Upload**.
