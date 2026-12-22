#!/bin/bash
#
# Builds a Mac App Store archive and an Apple Distribution-signed .pkg.
#
#     ./scripts/archive-appstore.sh
#
# The .pkg is ready for App Store Connect/Transporter/AppRunway upload.
# Xcode must be signed in to the team account and allowed to update
# provisioning profiles with -allowProvisioningUpdates.

set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
PROJECT_NAME="BriffJason"
APP_NAME="Briff Jason"
TEAM_ID="8ZHG6P989M"
OUTPUT_DIR="$ROOT/build/AppStore"
ARCHIVE="$OUTPUT_DIR/$APP_NAME.xcarchive"
EXPORT_DIR="$OUTPUT_DIR/export"
EXPORT_OPTIONS="$ROOT/scripts/AppStoreExportOptions.plist"

mkdir -p "$OUTPUT_DIR"
python3 scripts/generate_project.py

rm -rf "$ARCHIVE" "$EXPORT_DIR"

echo "==> Archiving $APP_NAME (Release)…"
xcodebuild \
    -project "$ROOT/$PROJECT_NAME.xcodeproj" \
    -scheme "$PROJECT_NAME" \
    -configuration Release \
    -archivePath "$ARCHIVE" \
    -destination 'generic/platform=macOS' \
    -allowProvisioningUpdates \
    archive

echo "==> Exporting App Store Connect package…"
xcodebuild \
    -exportArchive \
    -archivePath "$ARCHIVE" \
    -exportPath "$EXPORT_DIR" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    -allowProvisioningUpdates

PKG="$EXPORT_DIR/$APP_NAME.pkg"
if [ ! -f "$PKG" ]; then
    echo "error: export did not produce $PKG" >&2
    exit 1
fi

pkgutil --check-signature "$PKG"
echo
echo "App Store package: $PKG"
