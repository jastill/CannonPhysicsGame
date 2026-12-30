# CI/CD Pipelines Guide

This repository uses **GitHub Actions** on Apple Silicon (`macos-15`) runners to automatically lint, test, archive, sign, and upload **CannonSiege**.

## Workflows

### 1. Continuous Integration (`.github/workflows/ci.yml`)
Runs on every push to `main`, pull request targeting `main`, or manual dispatch:
- **`Build & Unit Tests (iOS Simulator)`**: regenerates `CannonSiege.xcodeproj` via `XcodeGen`, boots an iPhone Simulator, runs `xcodebuild test` across all physics/ballistics/geometry tests, writes a job summary, and uploads `TestResults.xcresult`.
- **`Verify Device Build & SwiftLint`**: lints Swift sources with `.swiftlint.yml` and verifies unsigned ARM64 `iphoneos` compilation.

### 2. TestFlight & App Store Release (`.github/workflows/release.yml`)
Mirrors `LicensePlateTracker`'s 3-secret Apple Cloud Signing workflow:
- **PRs touching `.github/workflows/release.yml` or `.github/ExportOptions.plist`** and **Actions → `release` → Run workflow**: runs a full archive + cloud-signing dry run without uploading.
- **Version tags (`v*`)** matching `MARKETING_VERSION` in `project.yml`: archives, cloud-signs using `.github/ExportOptions.plist`, and uploads directly to **App Store Connect → TestFlight**.

See [docs/TESTFLIGHT_APPSTORE_SETUP.md](TESTFLIGHT_APPSTORE_SETUP.md) for the 3 required `APPSTORE_API_*` secrets.

### 3. Dependency Automation (`.github/dependabot.yml`)
Checks weekly for updated GitHub Actions versions and opens PRs automatically.
