#!/usr/bin/env bash
set -euo pipefail

# Local one-command Archive, Export, and Upload script for TestFlight / App Store Connect.
# Usage:
#   APPLE_TEAM_ID=XXXXXXXXXX \
#   ASC_API_KEY_ID=YYYYYYYYYY \
#   ASC_API_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx \
#   ASC_API_KEY_PATH=/path/to/AuthKey_YYYYYYYYYY.p8 \
#   ./scripts/upload_testflight.sh 1.0.0 1

VERSION="${1:-1.0.0}"
BUILD_NUMBER="${2:-1}"
BUNDLE_ID="${APP_BUNDLE_ID:-mobi.astill.games.cannonsiege}"
ARCHIVE_PATH="build/CannonSiege.xcarchive"
EXPORT_PATH="build/export"

: "${APPLE_TEAM_ID:?Set APPLE_TEAM_ID to your 10-character Apple Developer Team ID}"

echo "==> Generating Xcode project via XcodeGen..."
xcodegen generate

echo "==> Archiving CannonSiege v${VERSION} (${BUILD_NUMBER}) for ${BUNDLE_ID}..."
rm -rf "$ARCHIVE_PATH" "$EXPORT_PATH"

xcodebuild archive \
  -project CannonSiege.xcodeproj \
  -scheme CannonSiege \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates

cat > build/ExportOptions.local.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>destination</key>
  <string>export</string>
  <key>method</key>
  <string>app-store-connect</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>stripSwiftSymbols</key>
  <true/>
  <key>teamID</key>
  <string>${APPLE_TEAM_ID}</string>
  <key>uploadSymbols</key>
  <true/>
  <key>manageAppVersionAndBuildNumber</key>
  <false/>
</dict>
</plist>
EOF

echo "==> Exporting App Store IPA..."
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist build/ExportOptions.local.plist \
  -allowProvisioningUpdates

IPA_PATH=$(find "$EXPORT_PATH" -name "*.ipa" | head -n 1)
echo "==> Exported IPA: $IPA_PATH"

if [[ -n "${ASC_API_KEY_ID:-}" && -n "${ASC_API_ISSUER_ID:-}" && -n "${ASC_API_KEY_PATH:-}" ]]; then
  mkdir -p "$HOME/.appstoreconnect/private_keys"
  cp "$ASC_API_KEY_PATH" "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_API_KEY_ID}.p8"
  echo "==> Validating and uploading to App Store Connect / TestFlight..."
  xcrun altool --validate-app -f "$IPA_PATH" -t ios --apiKey "$ASC_API_KEY_ID" --apiIssuer "$ASC_API_ISSUER_ID"
  xcrun altool --upload-app -f "$IPA_PATH" -t ios --apiKey "$ASC_API_KEY_ID" --apiIssuer "$ASC_API_ISSUER_ID"
  echo "==> Upload complete! Check App Store Connect -> TestFlight."
else
  echo "==> ASC_API_KEY_* env vars not set; skipping automatic upload."
  echo "    Open $ARCHIVE_PATH in Xcode Organizer or set ASC_API_KEY_ID, ASC_API_ISSUER_ID, and ASC_API_KEY_PATH to upload via CLI."
fi
