#!/bin/bash
# Removes Stele. Everything goes to the Trash, so you can still change your mind.
# Your Windows games and their saves stay on this Mac unless you type "yes" when asked.
#
# For testing: STELE_DIR=<folder Stele was installed into>
set -euo pipefail

step() { printf '\n\033[1m%s\033[0m\n' "$1"; }
is_open() { ps -axww -o args= | APP="$1/Contents/" awk 'index($0, ENVIRON["APP"]) == 1 { n++ } END { exit !n }'; }

main() {
  [ "$(id -u)" != 0 ] || { echo "Please run the same line again without sudo." >&2; exit 1; }
  local games="$HOME/Library/Application Support/Stele" app shortcut answer="" found=""

  for app in ${STELE_DIR:+"$STELE_DIR/Stele.app"} /Applications/Stele.app "$HOME/Applications/Stele.app"; do
    [ -d "$app" ] || continue
    [ -z "${STELE_DIR:-}" ] || [ "$app" = "$STELE_DIR/Stele.app" ] || continue
    if is_open "$app"; then
      step "Stele is open"
      echo "Close your game, Steam and Stele. This carries on by itself."
      while is_open "$app"; do sleep 1; done
    fi
    trash "$app"; found=yes
  done
  # Double-click shortcuts made with "Make a Mac app for it". They only open Stele.
  for shortcut in "$HOME"/Applications/*.app; do
    if plutil -extract SteleGame raw "$shortcut/Contents/Info.plist" > /dev/null 2>&1; then trash "$shortcut"; fi
  done
  if [ -n "$found" ]; then step "Stele is in the Trash."; else step "Stele isn't in your Applications folder."; fi

  if [ -d "$games" ]; then
    echo "Your Windows games and their saves are still on this Mac ($(du -sh "$games" 2>/dev/null | cut -f1 | tr -d ' '))."
    printf 'Type yes to put them in the Trash too, or press Return to keep them: '
    { read -r answer < /dev/tty; } 2>/dev/null || echo
    if [ "$answer" = yes ]; then
      trash "$games"; [ ! -d "$HOME/Library/Logs/Stele" ] || trash "$HOME/Library/Logs/Stele"
      defaults delete app.stele.launcher > /dev/null 2>&1 || true
      step "Your games are in the Trash. Empty it to get the space back."
    else
      step "Your games were kept. Install Stele again and they're back."
    fi
  fi
  echo
}

main "$@"
