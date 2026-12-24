#!/bin/bash
# Makes the files of a release: the packed app, the install and uninstall scripts, and the engine's source code.
#   ./release.sh <engine folder> <CodeWeavers' source file> <output folder>
# engine/get-source.sh downloads that source file. Nothing is uploaded.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; engine="$1"; source="$2"; out="$3"
mkdir -p "$out"; work="$(mktemp -d "$out/.releasing.XXXXXX")"; trap 'rm -rf "$work"' EXIT
cp -c -R "$engine" "$work/engine"
"$here/engine/make-shareable.sh" "$work/engine"
"$here/package.sh" "$work/engine" "$work"
version="$(plutil -extract CFBundleShortVersionString raw "$work/Stele.app/Contents/Info.plist")"
packed="Stele-$version.tar.xz"
pack() { COPYFILE_DISABLE=1 tar --uid 0 --gid 0 --uname '' --gname '' --no-xattrs -cf - -C "$1" "$2" | xz -T0 --x86 --lzma2=preset=8 > "$3"; }
pack "$work" Stele.app "$out/$packed" & app=$!
# The source of the engine's Wine, exactly as built: CodeWeavers' files with engine/uncork.patch applied.
"$here/engine/get-source.sh" "$work/source" "$source" > /dev/null
mv "$work/source/sources/wine" "$work/wine-for-stele-$version"
pack "$work" "wine-for-stele-$version" "$out/wine-source-for-stele-$version.tar.xz"
wait $app
sum="$(shasum -a 256 "$out/$packed" | cut -d' ' -f1)"; mb=$(( ($(stat -f %z "$out/$packed") + 500000) / 1000000 ))
sed -e "s/@VERSION@/$version/" -e "s/@CHECKSUM@/$sum/" -e "s/@MEGABYTES@/$mb/" "$here/install.sh" > "$out/install.sh"
cp "$here/uninstall.sh" "$out/uninstall.sh"
chmod +x "$out/install.sh" "$out/uninstall.sh"
! grep -q '@[A-Z]*@' "$out/install.sh" || { echo "install.sh still has blanks" >&2; exit 1; }
ls -l "$out"
