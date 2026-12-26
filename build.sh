#!/bin/zsh
# Builds and signs "G3M for Mac.app". Set APP_OUTPUT to build somewhere else.
set -eu
cd "$(dirname "$0")"
APP="${APP_OUTPUT:-$PWD/outputs/G3M for Mac.app}"
[[ -z "${SIGNING_IDENTITY:-}" && -f work/signing-identity ]] && SIGNING_IDENTITY="$(cat work/signing-identity)"
# Without SIGNING_IDENTITY the app is signed for this Mac only, and macOS asks for Input Monitoring again after each build.
: "${SIGNING_IDENTITY:=-}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" work/module-cache
xcrun swiftc ${=SWIFT_OPT--O} -parse-as-library -swift-version 5 -target arm64-apple-macos15.0 -module-cache-path work/module-cache \
  Sources/App.swift Sources/Core/*.swift Sources/UI/*.swift -o "$APP/Contents/MacOS/G3MMac"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
rm -f "$APP/Contents/Resources/WindowsMacroKeyLabels.json"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>G3MMac</string>
<key>CFBundleIdentifier</key><string>local.g3m.mac.preview</string>
<key>CFBundleName</key><string>G3M for Mac</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --options runtime --sign "$SIGNING_IDENTITY" "$APP"
echo "Built $APP"
