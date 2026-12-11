#!/bin/bash
# Builds "build/Toolbar Hider.app" with swiftc (Command Line Tools are enough, Xcode is not required).
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Toolbar Hider"
BUNDLE_ID="com.vovsi.toolbarhider"
MIN_MACOS="13.0"
APP="build/$APP_NAME.app"

VERSION=$(cat VERSION)
SHA=$(git rev-parse HEAD 2>/dev/null || echo unknown)
BUILD_NUMBER=$(git rev-list --count HEAD 2>/dev/null || echo 1)
# Strip credentials if the remote URL contains any.
REPO_URL=$(git remote get-url origin 2>/dev/null | sed -E 's#(https?://)[^@/]*@#\1#' || true)
REPO_URL=${REPO_URL:-https://github.com/vovsi/toolbar-hider.git}
# A stable signing identity keeps the Accessibility permission across rebuilds; "-" means ad-hoc.
SIGN_IDENTITY=${TH_SIGN_IDENTITY:--}

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling…"
swiftc -O -swift-version 5 \
    -target "$(uname -m)-apple-macos$MIN_MACOS" \
    -o "$APP/Contents/MacOS/ToolbarHider" \
    Sources/*.swift

cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>ToolbarHider</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>ru</string></array>
    <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>THCommitSHA</key><string>$SHA</string>
    <key>THRepoURL</key><string>$REPO_URL</string>
    <key>THSignIdentity</key><string>$SIGN_IDENTITY</string>
</dict>
</plist>
PLIST

if ! codesign --force --deep --sign "$SIGN_IDENTITY" "$APP" >/dev/null 2>&1; then
    echo "warning: signing with \"$SIGN_IDENTITY\" failed, falling back to ad-hoc" >&2
    codesign --force --deep --sign - "$APP" >/dev/null 2>&1
fi
echo "Built $APP ($VERSION, ${SHA:0:7}, signed: $SIGN_IDENTITY)"
