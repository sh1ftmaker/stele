#!/bin/bash
# Copies installed games, saves and game settings from an old Wine Steam setup into Stele's.
# The old setup is only read. Copies are instant clones and take no extra space.
# Run it before signing in to the new Steam, so there are no newer saves to clash with.
#   move-old-steam.sh <old prefix folder> <Stele home folder> <old Windows user name> [engine folder]
# Ends with status 0 only when every file was compared and matches.
set -euo pipefail
old="$1/drive_c"; home="$2"; new="$home/Windows/drive_c"; olduser="$old/users/$3"; newuser="$new/users/crossover"
engine="${4:-/Applications/Stele.app/Contents/Resources/engine}"
osteam="$old/Program Files (x86)/Steam"; nsteam="$new/Program Files (x86)/Steam"
[ -f "$osteam/steam.exe" ] && [ -f "$nsteam/steam.exe" ] && [ -d "$olduser" ] && [ -d "$newuser" ] || { echo "Steam must exist in both setups" >&2; exit 1; }
if ps -axww -o args= | grep -qiE '^[a-z]:\\.*steam\.exe'; then echo "Quit Steam first" >&2; exit 1; fi
bad=0

# Same files, same sizes. Contents can't differ: these are clones made a moment ago.
listing() { (cd "$1" && find . -type f -exec stat -f '%z %N' {} + | sort | shasum); }

mkdir -p "$nsteam/steamapps/common" "$nsteam/userdata"
for m in "$osteam"/steamapps/appmanifest_*.acf; do
  [ -f "$m" ] || continue
  dir="$(sed -n 's/^[[:space:]]*"installdir"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$m" | head -1)"
  [ -n "$dir" ] && [ -d "$osteam/steamapps/common/$dir" ] || continue
  to="$nsteam/steamapps/common/$dir"
  if [ ! -e "$to" ]; then
    rm -rf "$to.moving"; cp -c -R -p "$osteam/steamapps/common/$dir" "$to.moving"; mv "$to.moving" "$to"
  fi
  if [ "$(listing "$osteam/steamapps/common/$dir")" = "$(listing "$to")" ]; then
    [ -e "$nsteam/steamapps/$(basename "$m")" ] || cp -p "$m" "$nsteam/steamapps/"
    echo "game checked: $dir"
  else echo "DIFFERENT: game $dir" >&2; bad=1; fi
done

# Cover art, so games have their pictures right away. Steam refreshes it by itself.
if [ -d "$osteam/appcache/librarycache" ]; then
  mkdir -p "$nsteam/appcache/librarycache"
  for d in "$osteam/appcache/librarycache"/*/; do
    n="$(basename "$d")"; [ -f "$nsteam/steamapps/appmanifest_$n.acf" ] && [ ! -e "$nsteam/appcache/librarycache/$n" ] && cp -c -R -p "${d%/}" "$nsteam/appcache/librarycache/" || true
  done
fi

# Copies one folder of saves. When both setups have a different version of a file, the new one
# stays and the old one is put next to it, so neither is lost.
saves() { # <from> <to> <name>
  [ -d "$1" ] && [ -n "$(ls -A "$1")" ] || return 0
  mkdir -p "$2"
  local f t kept=0 count=0
  while IFS= read -r -d '' f; do
    t="$2/${f#"$1"/}"; count=$((count+1)); mkdir -p "$(dirname "$t")"
    if [ ! -e "$t" ]; then cp -c -p "$f" "$t"
    elif ! cmp -s "$f" "$t"; then t="$t.from-old-setup"; [ -e "$t" ] || cp -c -p "$f" "$t"; kept=$((kept+1)); fi
    cmp -s "$f" "$t" || { echo "DIFFERENT: $f" >&2; bad=1; }
  done < <(find "$1" -type f -print0)
  if [ $kept -gt 0 ]; then echo "BOTH VERSIONS KEPT: $3, $kept of $count files (look for .from-old-setup)" >&2; bad=1
  else echo "saves checked: $3 ($count files)"; fi
}
saves "$osteam/userdata" "$nsteam/userdata" "Steam userdata"
for folder in "Documents" "Saved Games" "Desktop"; do [ -L "$olduser/$folder" ] || saves "$olduser/$folder" "$newuser/$folder" "$folder"; done
saves "$old/users/Public/Documents" "$new/users/Public/Documents" "Public Documents"
for area in Local LocalLow Roaming; do
  for d in "$olduser/AppData/$area"/*/; do
    n="$(basename "$d")"; case "$n" in Microsoft|Steam|Temp|CEF|"*") continue;; esac
    saves "${d%/}" "$newuser/AppData/$area/$n" "$area/$n"
  done
done

# Some games keep settings or saves in the registry instead.
reg="$home/old-game-settings.reg"
python3 -I - "$1/user.reg" "$reg" <<'PY'
import re, sys
skip = re.compile(r'Software\\\\(Wine|Microsoft|Classes|Valve|Policies|Google|Chromium|GStreamer|Khronos|Clients|Winetricks)(\\\\|$)', re.I)
out, keep, unknown = [], False, 0
for line in open(sys.argv[1], encoding='utf-8', errors='surrogateescape').read().split('\n'):
    if line.startswith('['):
        key = line[1:line.rindex(']')]
        keep = key.startswith('Software\\\\') and not skip.match(key)
        if keep: out.append('\n[HKEY_CURRENT_USER\\' + key.replace('\\\\', '\\') + ']')
    elif keep and line and line[0] in '"@ ':
        if re.match(r'("(\\.|[^"\\])*"|@)=str\(', line): unknown += 1
        else: out.append(line)
open(sys.argv[2], 'w', encoding='utf-16', errors='replace').write('Windows Registry Editor Version 5.00\n' + '\n'.join(out) + '\n')
print('registry settings:', sum(l.startswith('\n[') for l in out), 'keys,', unknown, 'values left out')
PY
WINEPREFIX="$home/Windows" WINESERVER="$engine/bin/wineserver" WINEMSYNC=1 WINEDEBUG=-all "$engine/lib/wine/x86_64-unix/wine" regedit /S "Z:${reg//\//\\}" || { echo "registry settings could not be added" >&2; bad=1; }
[ $bad = 0 ] && echo "ALL CHECKED" || echo "SOMETHING NEEDS A LOOK (see above). Keep the old setup." >&2
exit $bad
