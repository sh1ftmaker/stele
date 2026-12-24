#!/bin/bash
# Models the emerald tablet with Blender, renders it and writes Stele.icns next to this script.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; blender="${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
"$blender" -b --factory-startup -P "$here/make-icon.py" -- "$work/full.png" 1024 256 1400 full >"$work/log" 2>&1
"$blender" -b --factory-startup -P "$here/make-icon.py" -- "$work/small.png" 1024 128 900 small >>"$work/log" 2>&1
[ -s "$work/full.png" ] && [ -s "$work/small.png" ] || { tail -20 "$work/log" >&2; exit 1; }
swiftc -O "$here/make-icon.swift" -o "$work/cut"
"$work/cut" "$work/full.png" "$work/small.png" "$work/Stele.iconset"
iconutil -c icns "$work/Stele.iconset" -o "$here/Stele.icns"
[ -z "${KEEP:-}" ] || cp -R "$work/." "$KEEP/"
echo "Wrote $here/Stele.icns"
