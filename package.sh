#!/bin/bash
# Builds Stele.app from the launcher sources plus a prepared engine folder.
#   ./package.sh <engine folder> <output folder>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
engine="$1"; out="$2"; version=1.0
[ -x "$engine/lib/wine/x86_64-unix/wine" ] || { echo "No engine in $engine" >&2; exit 1; }
# The name of the engine follows from its contents, so the app knows when Windows needs updating.
engine_version="26.3.0-$(cd "$engine" && find . -type f -print0 | sort -z | xargs -0 shasum | shasum | cut -c1-10)"
# Everything is built in a fresh folder and swapped in at the end. Old parts can't be left behind.
mkdir -p "$out"; work="$(mktemp -d "$out/.building.XXXXXX")"; trap 'rm -rf "$work"' EXIT; app="$work/Stele.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos26.0 -parse-as-library "$here"/Sources/*.swift -o "$app/Contents/MacOS/Stele"
cp "$here/art/Stele.icns" "$here/mods/novafix-overlay/novafix-overlay.asi" "$app/Contents/Resources/"
# the terms of everything inside travel with the app
mkdir -p "$app/Contents/Resources/licenses"
cp "$here/LICENSE" "$here/THIRD-PARTY.md" "$here"/licenses/*.txt "$app/Contents/Resources/licenses/"
# cp -c makes instant copy-on-write clones on APFS
cp -c -R "$engine" "$app/Contents/Resources/engine"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Stele</string>
<key>CFBundleDisplayName</key><string>Stele</string>
<key>CFBundleIdentifier</key><string>app.stele.launcher</string>
<key>CFBundleExecutable</key><string>Stele</string>
<key>CFBundleIconFile</key><string>Stele</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>1</string>
<key>SteleEngineVersion</key><string>$engine_version</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.games</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>Runs on Wine 11 from CodeWeavers' CrossOver 26.3 source code (LGPL), with DXMT, DXVK, MoltenVK, GStreamer and Apple's D3DMetal. Not made or endorsed by CodeWeavers, Valve or Apple.</string>
<key>NSMicrophoneUsageDescription</key><string>A Windows game wants to use the microphone, for example for voice chat.</string>
<key>NSCameraUsageDescription</key><string>A Windows program wants to use the camera.</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>Windows games use Bluetooth to find your game controller.</string>
<key>NSDownloadsFolderUsageDescription</key><string>Stele needs this to open the installer you picked from Downloads.</string>
<key>NSDesktopFolderUsageDescription</key><string>Stele needs this to open the game you picked from your Desktop.</string>
<key>NSDocumentsFolderUsageDescription</key><string>Stele needs this to open the game you picked from Documents.</string>
<key>NSRemovableVolumesUsageDescription</key><string>Stele needs this to open games on your external drive.</string>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>Stele game</string><key>CFBundleURLSchemes</key><array><string>stele</string></array></dict></array>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>Windows program</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>Alternate</string>
<key>CFBundleTypeExtensions</key><array><string>exe</string><string>msi</string></array>
</dict></array>
</dict></plist>
PLIST
plutil -lint -s "$app/Contents/Info.plist"
codesign --force -s - "$app/Contents/MacOS/Stele"
codesign --force -s - "$app"
codesign --verify --strict "$app"
[ -e "$out/Stele.app" ] && mv "$out/Stele.app" "$work/previous.app"
mv "$app" "$out/Stele.app"
echo "Built $out/Stele.app with engine $engine_version"
