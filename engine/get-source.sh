#!/bin/bash
# Gets the source code Stele's engine is built from: CodeWeavers' CrossOver 26.3.0, with Stele's patch applied to Wine.
#   get-source.sh <new folder> [already downloaded crossover-sources-26.3.0.tar.gz]
set -euo pipefail
link=https://media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz
checksum=ac99c8ca4b3848f3e81784135f023df266b61c2345726ea55a50b3e030dd6872
here="$(cd "$(dirname "$0")" && pwd)"; out="$1"; file="${2:-}"
[ ! -e "$out" ] || { echo "$out already exists; pick a new folder" >&2; exit 1; }
mkdir -p "$out"
if [ -z "$file" ]; then
  file="$out/crossover-sources-26.3.0.tar.gz"
  echo "Downloading CodeWeavers' source code (149 MB)"
  curl -fL --progress-bar --retry 3 -o "$file" "$link"
fi
[ "$(shasum -a 256 "$file" | cut -d' ' -f1)" = "$checksum" ] || { echo "$file isn't the file this patch was made for" >&2; exit 1; }
tar -xzf "$file" -C "$out"
patch -s -p1 -d "$out/sources/wine" < "$here/uncork.patch"
echo "Ready in $out/sources"
