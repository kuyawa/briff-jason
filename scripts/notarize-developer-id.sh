#!/bin/bash
#
# Builds a Developer ID-signed Briff Jason.app, has Apple notarize it,
# staples the ticket, verifies it with Gatekeeper, and writes a distribution zip.
#
#     NOTARYTOOL_KEY_PATH=~/AuthKey_ABC123.p8 \
#     NOTARYTOOL_KEY_ID=ABC123 \
#     NOTARYTOOL_ISSUER_ID=00000000-0000-0000-0000-000000000000 \
#     ./scripts/notarize-developer-id.sh
#
# The Team ID, Developer ID Application certificate, and App Store Connect API
# key must belong to the same Apple Developer team. This is separate from
# scripts/archive-appstore.sh and never replaces the App Store archive.

set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
PROJECT_NAME="BriffJason"
APP_NAME="Briff Jason"
TEAM_ID="8ZHG6P989M"
VERSION="1.0.0"
OUTPUT_DIR="$ROOT/build/DeveloperID"
ARCHIVE="$OUTPUT_DIR/$APP_NAME.xcarchive"
EXPORT_DIR="$OUTPUT_DIR/export"
EXPORT_OPTIONS="$ROOT/scripts/DeveloperIDExportOptions.plist"
APP="$EXPORT_DIR/$APP_NAME.app"
ZIP="$OUTPUT_DIR/Briff-Jason-$VERSION.zip"
RESULT="$OUTPUT_DIR/notarytool-result.json"

: "${NOTARYTOOL_KEY_PATH:?Set NOTARYTOOL_KEY_PATH to the App Store Connect API key .p8 file}"
: "${NOTARYTOOL_KEY_ID:?Set NOTARYTOOL_KEY_ID to the API key ID}"
: "${NOTARYTOOL_ISSUER_ID:?Set NOTARYTOOL_ISSUER_ID to the App Store Connect issuer ID}"

if [ ! -f "$NOTARYTOOL_KEY_PATH" ]; then
    echo "error: NOTARYTOOL_KEY_PATH is not a file: $NOTARYTOOL_KEY_PATH" >&2
    exit 1
fi

if ! security find-identity -v -p codesigning 2>/dev/null | grep 'Developer ID Application' > /dev/null; then
    echo "error: no Developer ID Application certificate is installed." >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
python3 scripts/generate_project.py
rm -rf "$ARCHIVE" "$EXPORT_DIR" "$ZIP" "$RESULT"

echo "==> Archiving $APP_NAME for Developer ID distribution…"
xcodebuild \
    -project "$ROOT/$PROJECT_NAME.xcodeproj" \
    -scheme "$PROJECT_NAME" \
    -configuration Release \
    -archivePath "$ARCHIVE" \
    -destination 'generic/platform=macOS' \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY='Developer ID Application' \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    archive > "$OUTPUT_DIR/archive.log" 2>&1

echo "==> Exporting the Developer ID-signed app…"
xcodebuild \
    -exportArchive \
    -archivePath "$ARCHIVE" \
    -exportPath "$EXPORT_DIR" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    -allowProvisioningUpdates > "$OUTPUT_DIR/export.log" 2>&1

if [ ! -d "$APP" ]; then
    echo "error: export did not produce $APP" >&2
    exit 1
fi
codesign --verify --deep --strict "$APP"
if ! codesign -dv --verbose=2 "$APP" 2>&1 | grep 'flags=0x10000(runtime)' > /dev/null; then
    echo "error: $APP is not built with the hardened runtime." >&2
    exit 1
fi

echo "==> Zipping the app for notarization submission…"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Submitting to Apple's notary service (this can take several minutes)…"
xcrun notarytool submit "$ZIP" \
    --key "$NOTARYTOOL_KEY_PATH" \
    --key-id "$NOTARYTOOL_KEY_ID" \
    --issuer "$NOTARYTOOL_ISSUER_ID" \
    --wait --output-format json > "$RESULT"

python3 - "$RESULT" <<'PY'
import json, sys
result = json.load(open(sys.argv[1]))
print("Notary status:", result.get("status"))
if result.get("status") != "Accepted":
    raise SystemExit("Notarization was not accepted. Run `xcrun notarytool log "
                     + str(result.get("id", "")) + "` with the same API-key credentials.")
PY

echo "==> Stapling the notarization ticket…"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"

echo "==> Checking Gatekeeper acceptance…"
spctl --assess --type execute --verbose=4 "$APP"

rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo
echo "Signed, notarized and stapled: $APP"
echo "GitHub distribution zip:       $ZIP"
shasum -a 256 "$ZIP"
