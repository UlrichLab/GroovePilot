#!/bin/bash
# Builds GroovePilot.app next to this script.
set -euo pipefail
cd "$(dirname "$0")"
[ -n "${BINARY:-}" ] || { swift build -c release --package-path app; BINARY=app/.build/release/GroovePilot; }
NAME="${NAME:-GroovePilot}"  # the visible name; change it here
APP="${APP:-GroovePilot.app}"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp "$BINARY" "$APP/Contents/MacOS/GroovePilot"
mkdir -p "$APP/Contents/Resources"; cp knowledge/themen.json knowledge/regler.json Befehle.txt docs/neues.json docs/THIRD-PARTY.md icon/icon.icns "$APP/Contents/Resources/"  # built-in knowledge
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.groovepilot.app</string>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleDisplayName</key><string>$NAME</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundleExecutable</key><string>GroovePilot</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.7.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
<key>NSMicrophoneUsageDescription</key><string>$NAME hears your commands while you use the talk key.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Your commands are turned into text right on this Mac.</string>
</dict></plist>
P
mkdir -p "$APP/Contents/Resources/de.lproj" "$APP/Contents/Resources/en.lproj"
cat > "$APP/Contents/Resources/de.lproj/InfoPlist.strings" <<P
"NSMicrophoneUsageDescription" = "$NAME hört deine Befehle, solange du die Sprechtaste benutzt.";
"NSSpeechRecognitionUsageDescription" = "Deine Befehle werden direkt auf diesem Mac in Text umgewandelt.";
P
echo "/* the texts in Info.plist */" > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
codesign --force --sign - "$APP"
echo "Done: $PWD/$APP"
