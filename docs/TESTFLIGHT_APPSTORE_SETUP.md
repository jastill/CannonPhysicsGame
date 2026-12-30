# TestFlight & App Store Connect Deployment Guide

Everything in this repository is pre-configured for **TestFlight** beta testing and **App Store Connect** submission:
- `CannonSiege/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` (opaque 1024×1024 RGB icon, zero alpha)
- `CannonSiege/Resources/PrivacyInfo.xcprivacy` (Apple Privacy Manifest)
- `ITSAppUsesNonExemptEncryption = NO` in `project.yml` (skips manual TestFlight export compliance prompt)
- `ExportOptions.plist` + `.github/workflows/testflight.yml` + `scripts/upload_testflight.sh`
- `AppStore/METADATA.md` + GitHub Pages hosted site (`site/` → `.github/workflows/pages.yml`):
  - Marketing URL: `https://jastill.github.io/CannonPhysicsGame/`
  - Support URL: `https://jastill.github.io/CannonPhysicsGame/support/`
  - Privacy Policy URL: `https://jastill.github.io/CannonPhysicsGame/privacy/`

---

## Option A: Fastest Local Push via Xcode Organizer (2 Minutes)

1. Open `CannonSiege.xcodeproj` in Xcode (`xcodegen generate && open CannonSiege.xcodeproj`).
2. Select the **CannonSiege** target → **Signing & Capabilities**:
   - Select your **Apple Developer Team**.
   - Ensure **Bundle Identifier** (`com.cannonsiege.app` or your unique reverse-DNS ID) is registered in your account.
3. In App Store Connect (https://appstoreconnect.apple.com), click **Apps → + → New App** with the matching Bundle ID.
4. In Xcode, select **Any iOS Device (arm64)** as the destination and choose **Product → Archive**.
5. In the **Organizer** window, click **Distribute App → App Store Connect → Upload**.
6. Within ~5–10 minutes the build appears in **App Store Connect → TestFlight**.

---

## Option B: Automated GitHub Actions Push to TestFlight (`.github/workflows/testflight.yml`)

### Step 1 — Create Signing Assets in Apple Developer Portal & App Store Connect
1. **Register Bundle ID**: https://developer.apple.com/account/resources/identifiers/list (`com.cannonsiege.app` or your own ID).
2. **Create App Store Connect Record**: https://appstoreconnect.apple.com → **Apps → + → New App**.
3. **Export Apple Distribution Certificate (`.p12`)**:
   - Create an **Apple Distribution** certificate in Apple Developer Portal, double-click to install in Keychain Access, right-click it → **Export…** as `distribution.p12` with a strong password.
4. **Create App Store Distribution Provisioning Profile (`.mobileprovision`)**:
   - Apple Developer Portal → **Profiles → + → App Store Connect** → choose your Bundle ID and Apple Distribution certificate → download `appstore.mobileprovision`.
5. **Create App Store Connect API Key (`.p8`)**:
   - App Store Connect → **Users and Access → Integrations → App Store Connect API → Generate API Key** (Role: **App Manager**).
   - Note the **Key ID**, **Issuer ID**, and download `AuthKey_<KEY_ID>.p8`.

### Step 2 — Add GitHub Repository Secrets
Run these commands from your terminal (using `gh` CLI) or add them in **GitHub → Settings → Secrets and variables → Actions**:

```bash
REPO="jastill/CannonPhysicsGame"

gh secret set APPLE_TEAM_ID --repo "$REPO" --body "YOUR_10_CHAR_TEAM_ID"
gh secret set APPLE_CERTIFICATE_PASSWORD --repo "$REPO" --body "YOUR_P12_EXPORT_PASSWORD"
base64 -i distribution.p12 | tr -d '\n' | gh secret set APPLE_CERTIFICATE_BASE64 --repo "$REPO"
base64 -i appstore.mobileprovision | tr -d '\n' | gh secret set PROVISIONING_PROFILE_BASE64 --repo "$REPO"

gh secret set ASC_API_KEY_ID --repo "$REPO" --body "YOUR_ASC_KEY_ID"
gh secret set ASC_API_ISSUER_ID --repo "$REPO" --body "YOUR_ASC_ISSUER_UUID"
base64 -i AuthKey_YOUR_ASC_KEY_ID.p8 | tr -d '\n' | gh secret set ASC_API_KEY_BASE64 --repo "$REPO"
```

### Step 3 — Trigger TestFlight Upload
Either:
- Push a tag: `git tag testflight/1.0.0-b1 && git push origin testflight/1.0.0-b1`, **or**
- Go to **GitHub → Actions → TestFlight & App Store Deploy → Run workflow** and enter version (`1.0.0`) and optional build number.

---

## Option C: One-Command Local CLI Upload (`scripts/upload_testflight.sh`)

```bash
APPLE_TEAM_ID="YOUR_TEAM_ID" \
ASC_API_KEY_ID="YOUR_KEY_ID" \
ASC_API_ISSUER_ID="YOUR_ISSUER_UUID" \
ASC_API_KEY_PATH="$HOME/Downloads/AuthKey_YOUR_KEY_ID.p8" \
./scripts/upload_testflight.sh 1.0.0 1
```
