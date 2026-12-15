#!/bin/zsh
# Assembles and signs the menu-bar app: .build/agent-spotter.app
#   SIGN_IDENTITY="agent-spotter dev"  Scripts/make-app.sh    # stable local identity (see make-dev-cert.sh)
#   Scripts/make-app.sh                                       # ad-hoc (macOS forgets permissions on every rebuild)
set -e
cd "$(dirname "$0")/.."
BUNDLE_ID="io.github.vlad-dobrescu.agent-spotter"   # changing this orphans every user's permission grant
APP=.build/agent-spotter.app
# Identity: $SIGN_IDENTITY, else the local "agent-spotter dev" cert if it exists, else ad-hoc.
if [[ -n "$SIGN_IDENTITY" ]]; then IDENTITY="$SIGN_IDENTITY"
elif security find-identity -p codesigning 2>/dev/null | grep -q '"agent-spotter dev"'; then IDENTITY="agent-spotter dev"
else IDENTITY="-"; fi

swift build -c release --product SpotterMenuBar >/dev/null
VERSION=$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/SpotterCore/Report/ReportBuilder.swift)
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/SpotterMenuBar "$APP/Contents/MacOS/agent-spotter"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>agent-spotter</string>
  <key>CFBundleDisplayName</key><string>agent-spotter</string>
  <key>CFBundleExecutable</key><string>agent-spotter</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Apache-2.0</string>
</dict></plist>
PLIST
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
codesign --verify --strict "$APP"
echo "built $APP (identity: $IDENTITY)"
if [[ "$1" == "--install" ]]; then
  # A normal location makes the "+" picker in Input Monitoring easy to use.
  mkdir -p ~/Applications && rm -rf ~/Applications/agent-spotter.app && cp -R "$APP" ~/Applications/
  echo "installed ~/Applications/agent-spotter.app (launch with: open -n ~/Applications/agent-spotter.app)"
fi
codesign -dr - "$APP" 2>&1 | sed 's/^/  /'
