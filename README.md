# Stele

A Mac launcher for Windows games and Steam. It carries its own Windows engine, built from the source code of
CrossOver 26.3.0 (Wine 11), so nothing else has to be installed.

## Using it

- **Steam games:** open Stele and press Play. New ones: Open Steam, install, and they show up in Stele.
- **Anything else:** drag a game, its installer or its folder onto the window, or press Add a Game.
- **Something looks wrong:** open the "..." menu under the game and choose "Doesn't work? Try another way".
- **Something is stuck:** Stop Everything in the menu bar.

Games, saves and settings live in `~/Library/Application Support/Stele`. Logs are in `~/Library/Logs/Stele`.
Deleting Stele.app keeps them; deleting that first folder erases every installed game and its saves.

## Mods

Replacement DLLs beside a game (NovaFix, FF13Fix, ReShade and so on) are picked up by themselves on the next start.

NovaFix and Steam's overlay hook the same graphics calls and send each other round in circles until the game dies
before its window opens. When a game uses NovaFix, Stele adds `addons/stele/novafix-overlay.asi` next to it, which
keeps the two apart. The overlay has to stay on: most controllers only work through it. The source is in
`mods/novafix-overlay`; run `build.sh` there after a change, then `package.sh`.

## The icon

`art/make-icon.sh` models and renders the emerald tablet with Blender and writes `art/Stele.icns`. The signs on it
are an invented script. Small sizes use their own render with fewer, bigger signs.

## The old name

Stele was called Uncork until December 2026. On its first start it takes over that setup by renaming its folder. The
engine still uses the old name inside (`uncork.patch`, the `UNCORK_...` settings), which nobody sees.

## Building it

    ./package.sh <engine folder> build

Only the launcher changed? Use the engine that is already there:
`/Applications/Stele.app/Contents/Resources/engine`.

To rebuild the engine itself (needs `bison`, `mingw-w64` and `ccache` from Homebrew):

1. Unpack CodeWeavers' CrossOver 26.3.0 source and apply `engine/uncork.patch` in `sources/wine` with `patch -p1`.
2. `engine/configure-engine.sh <work folder>`, then `make` in its `build` folder.
3. `engine/assemble-engine.sh` puts the engine folder together.

## What the patch changes

- `ntdll` (loader): graphics layers per program, and a note of every running program for the launcher.
- `ntdll` (threadpool): a pipe closed while still waiting no longer crashes the program (Bongo Cat).
- `kernelbase`: keeps the graphics of Steam's browser in one process; separately it crashes.
- `win32u`: hides a Vulkan feature that doesn't work here.
- `wineboot`: programs don't start by themselves with Windows.
- `dwmapi`, `winemac.drv`: see-through overlay windows, and clicks that pass through them (Bongo Cat).

32-bit code must be built with `-msse2 -mfpmath=sse`, as `configure-engine.sh` does. Without it, games lag
and their sound breaks up under Rosetta.
