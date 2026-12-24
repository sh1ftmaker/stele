#!/bin/bash
# Turns a finished Wine build into the engine folder Stele ships.
#   assemble-engine.sh <wine build dir> <support libraries dir> <graphics layers dir> <mono+gecko dir> <output dir>
set -euo pipefail
build="$1"; libs="$2"; gfx="$3"; addons="$4"; out="$5"
export PATH=/opt/homebrew/opt/bison/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin
stage="$(mktemp -d)"
make -C "$build" -j10 install-lib DESTDIR="$stage" >/dev/null
[ ! -e "$out" ] || { echo "$out already exists; pick a new folder" >&2; exit 1; }
mkdir -p "$out"
cp -R "$stage/opt/uncork/." "$out/"
cp -c -R "$libs/." "$out/lib/"
mkdir -p "$out/graphics"
cp -c -R "$gfx/d3dmetal" "$gfx/dxmt" "$gfx/d9vk" "$out/graphics/"
# a finished engine's own graphics folder works as input too
if [ -d "$gfx/dxvk3" ]; then cp -c -R "$gfx/dxvk3" "$out/graphics/dxvk"; else cp -c -R "$gfx/dxvk" "$out/graphics/dxvk"; fi
# tell the Vulkan loader where the two Metal drivers are
mkdir -p "$out/graphics/vulkan"
icd() { printf '{ "file_format_version": "1.0.1", "ICD": { "library_path": "../../lib/%s", "api_version": "%s"%s } }\n' "$2" "$3" "$4" > "$out/graphics/vulkan/$1.json"; }
icd kosmickrisp libvulkan_kosmickrisp.dylib 1.4.0 ''
icd moltenvk libMVK.dylib 1.4.0 ', "is_portability_driver": false'
cp -c -R "$addons/mono" "$addons/gecko" "$out/share/wine/"
# video playback: let Wine's GStreamer module find the bundled framework
for m in "$out"/lib/wine/x86_64-unix/winegstreamer.so; do
  install_name_tool -add_rpath @loader_path/../../GStreamer.framework/Versions/1.0/lib "$m" 2>/dev/null || true
  codesign --force -s - "$m"
done
du -sh "$out"
