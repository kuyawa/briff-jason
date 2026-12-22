#!/bin/bash
#
# Builds a standalone Release copy of Briff Jason.app into build/.
#
#     ./scripts/build-app.sh
#     ./scripts/build-app.sh Debug
#
# Release builds are sandboxed and hardened, with user-selected file access,
# security-scoped bookmarks, and printing entitlements.
# Debug builds keep the sandbox off for unit/UI test fixtures. When the local
# "PrivateDev CodeSign" certificate exists it is used so macOS privacy grants
# stay stable across rebuilds; elsewhere the build falls back to an ad-hoc
# signature. App Store archives use the separate archive-appstore.sh script.

set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
CONFIGURATION="${1:-Release}"
PROJECT_NAME="BriffJason"
PRODUCT_DISPLAY_NAME="Briff Jason"
DERIVED="$ROOT/.build/DerivedData"
LOG="$ROOT/.build/build-${CONFIGURATION}.log"
OUTPUT_DIR="$ROOT/build"
OUTPUT_APP="$OUTPUT_DIR/$PRODUCT_DISPLAY_NAME.app"

mkdir -p "$ROOT/.build"
python3 scripts/generate_project.py

SIGN_IDENTITY="-"
if security find-identity -v -p codesigning 2>/dev/null | grep -q '"PrivateDev CodeSign"'; then
    SIGN_IDENTITY="PrivateDev CodeSign"
fi

echo "==> Building $PROJECT_NAME ($CONFIGURATION)…"
if ! xcodebuild \
    -project "$ROOT/$PROJECT_NAME.xcodeproj" \
    -scheme "$PROJECT_NAME" \
    -configuration "$CONFIGURATION" \
    -derivedDataPath "$DERIVED" \
    CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
    CODE_SIGN_STYLE=Manual \
    DEVELOPMENT_TEAM="" \
    build > "$LOG" 2>&1; then
    echo "error: xcodebuild failed. Last lines of $LOG:" >&2
    tail -40 "$LOG" >&2
    exit 1
fi

grep -E "warning:" "$LOG" | grep -v "AppIntents" | head -20 || true
grep -q "BUILD SUCCEEDED" "$LOG" || {
    echo "error: xcodebuild exited without reporting BUILD SUCCEEDED" >&2
    exit 1
}

BUILT_APP="$DERIVED/Build/Products/$CONFIGURATION/$PRODUCT_DISPLAY_NAME.app"
if [ ! -d "$BUILT_APP" ]; then
    echo "error: no app bundle at $BUILT_APP" >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
case "$OUTPUT_APP" in
    "$ROOT/build/"*) ;;
    *) echo "error: refusing to replace unexpected path $OUTPUT_APP" >&2; exit 1 ;;
esac
rm -rf "$OUTPUT_APP"
ditto "$BUILT_APP" "$OUTPUT_APP"

codesign --verify --deep --strict "$OUTPUT_APP"

echo
echo "Built:      $OUTPUT_APP"
echo "Bundle ID:  $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$OUTPUT_APP/Contents/Info.plist")"
echo "Version:    $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$OUTPUT_APP/Contents/Info.plist")"
echo "Signature:  $(codesign -dv --verbose=2 "$OUTPUT_APP" 2>&1 | awk -F= '/^Authority=/{print $2; exit}')"
echo "Size:       $(du -sh "$OUTPUT_APP" | awk '{print $1}')"
echo
echo "Run it:     open \"$OUTPUT_APP\""
