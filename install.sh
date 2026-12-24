#!/bin/bash
# Installs Stele, or updates it. Your games and saves are never touched.
#
# What this does, in order:
#   1. Checks that this Mac can run Stele.
#   2. Installs Apple's Rosetta if it's missing. Apple asks you to agree to its terms.
#   3. Downloads Stele from github.com/sh1ftmaker/stele and checks that the file arrived unchanged.
#   4. Puts Stele in your Applications folder and opens it.
# It doesn't use sudo and doesn't change any settings.
#
# For testing: STELE_DIR=<folder to install into>  STELE_FROM=<folder link to download from>  STELE_NO_OPEN=1
set -euo pipefail

# release.sh fills these in for each release.
version="@VERSION@"; checksum="@CHECKSUM@"; megabytes="@MEGABYTES@"

step() { printf '\n\033[1m%s\033[0m\n' "$1"; }
stop() { printf '\n\033[1mStele could not be installed.\033[0m\n%s\n\n' "$1" >&2; exit 1; }

# Stele itself, or Windows programs it started. They run from inside the app, so it can't be replaced under them.
is_open() { ps -axww -o args= | APP="$1/Contents/" awk 'index($0, ENVIRON["APP"]) == 1 { n++ } END { exit !n }'; }

# Everything is in one function, so a half-downloaded script does nothing at all.
main() {
  printf '\n\033[1mInstalling Stele %s\033[0m\n' "$version"

  [ "$(uname -s)" = Darwin ] || stop "Stele only runs on a Mac."
  [ "$(id -u)" != 0 ] || stop "Please run the same line again without sudo."
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] ||
    stop "Stele needs a Mac with an Apple chip (M1 or newer). This one has an Intel processor."
  local macos; macos="$(sw_vers -productVersion)"
  [ "${macos%%.*}" -ge 26 ] ||
    stop "Stele needs macOS 26 or newer, and this Mac has macOS $macos. You can update it in System Settings > General > Software Update."

  # An existing copy is updated where it is. Accounts that can't change /Applications get their own folder.
  local folder="${STELE_DIR:-}"
  if [ -z "$folder" ]; then
    folder=/Applications
    if [ ! -w /Applications ] || { [ -d "$HOME/Applications/Stele.app" ] && [ ! -d /Applications/Stele.app ]; }; then folder="$HOME/Applications"; fi
  fi
  mkdir -p "$folder"
  local app="$folder/Stele.app" free
  free="$(df -Pk "$folder" | awk 'NR==2 { print int($4 / 1048576) }')"
  [ "$free" -ge 3 ] || stop "Your disk has only $free GB free. Stele needs 3 GB, and games need more on top of that."

  if [ ! -f /Library/Apple/usr/share/rosetta/rosetta ]; then
    step "Installing Apple's Rosetta, which Windows games need"
    echo "Apple asks you to agree to its terms: type A and press Return."
    { softwareupdate --install-rosetta < /dev/tty; } || true
    [ -f /Library/Apple/usr/share/rosetta/rosetta ] || stop "Rosetta wasn't installed. Run the same line again to have another go."
  fi

  work="$(mktemp -d "${TMPDIR:-/tmp}/stele.XXXXXX")"; trap 'rm -rf "$work"' EXIT

  step "Downloading ($megabytes MB)"
  curl -fL --progress-bar --retry 3 --connect-timeout 20 -o "$work/Stele.tar.xz" \
    "${STELE_FROM:-https://github.com/sh1ftmaker/stele/releases/download/v$version}/Stele-$version.tar.xz" < /dev/null ||
    stop "The download didn't finish. Check your internet connection, then run the same line again."
  [ "$(shasum -a 256 "$work/Stele.tar.xz" | cut -d' ' -f1)" = "$checksum" ] ||
    stop "The download arrived damaged. Run the same line again."

  step "Unpacking"
  tar -xf "$work/Stele.tar.xz" -C "$work" && codesign --verify --strict "$work/Stele.app" ||
    stop "The download couldn't be unpacked. Run the same line again."

  if is_open "$app"; then
    step "Stele is open"
    echo "Close your game, Steam and Stele. This carries on by itself."
    while is_open "$app"; do sleep 1; done
  fi

  local updated=""
  if [ -e "$app" ]; then
    updated=yes
    mv "$app" "$work/previous.app" ||
      stop "macOS didn't let Terminal replace the old Stele. Drag Stele from $folder to the Trash, then run the same line again. Your games stay."
  fi
  if ! mv "$work/Stele.app" "$app"; then
    [ -z "$updated" ] || mv "$work/previous.app" "$app"
    stop "Stele couldn't be put in $folder."
  fi

  if [ -n "$updated" ]; then step "Done. Stele is up to date, and your games are where you left them."
  else step "Done. Stele is in $folder, next to your other apps."; fi
  if [ -z "${STELE_NO_OPEN:-}" ]; then
    echo "Opening it now. You can close this window."
    open "$app"
  fi
  echo
}

main "$@"
