#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v swift >/dev/null 2>&1; then
  echo "Swift was not found. Install Xcode from the App Store, open it once, then rerun this file."
  read -r -p "Press Return to close..."
  exit 1
fi

echo "[1/3] Running decoder tests..."
swift run -c debug TrackTypeCoreTests

echo "[2/3] Building TrackType..."
BIN_DIR="$(swift build -c release --show-bin-path)"
swift build -c release

APP="$PWD/TrackType.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/TrackTypeApp" "$APP/Contents/MacOS/TrackType"
cp "$PWD/CustomWords.txt" "$APP/Contents/Resources/CustomWords.txt"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>TrackType</string>
  <key>CFBundleIdentifier</key><string>local.prototype.TrackType</string>
  <key>CFBundleName</key><string>TrackType</string>
  <key>CFBundleDisplayName</key><string>TrackType</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
fi

echo "[3/3] Launching TrackType.app..."
open "$APP"
echo
cat <<'TXT'
TrackType is running in the menu bar as ⌁T.

To test:
  1. Put the caret in a text field (TextEdit/Notes/Safari is fine).
  2. Click ⌁T in the menu bar → Start Swipe Input.
  3. Grant Accessibility permission when macOS asks.
  4. Glide one finger on the trackpad following the on-screen QWERTY map.
  5. Lift to insert the best candidate + space.

If generated text does not reach the target app, open:
System Settings → Privacy & Security → Accessibility
and enable TrackType. Then relaunch the app.
TXT
