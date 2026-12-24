# Building Stele

You don't need any of this to use Stele. The [install steps](../README.md#install) are much quicker.

## The launcher

Needs Apple's Command Line Tools (`xcode-select --install`). Install Stele first, then reuse the engine inside it:

```bash
./package.sh /Applications/Stele.app/Contents/Resources/engine build
```

## The engine

It is built from CodeWeavers' source code for CrossOver 26.3.0, plus one patch. Needs `bison`, `mingw-w64` and `ccache` from Homebrew.

1. `engine/get-source.sh <new folder>` downloads the source code from CodeWeavers and applies `engine/uncork.patch`.
2. `engine/configure-engine.sh <work folder>`, then `make` in its `build` folder. The top of the script shows how that folder is laid out.
3. `engine/assemble-engine.sh` puts the engine together with the graphics layers, libraries, Mono and Gecko.
   The quickest place to get those is an installed Stele. [THIRD-PARTY.md](../THIRD-PARTY.md) says where each comes from.

32-bit code must be built with `-msse2 -mfpmath=sse`, as `configure-engine.sh` does. Without it, games lag
and their sound breaks up under Rosetta.

### What the patch changes

- `ntdll` (loader): graphics layers per program, and a note of every running program for the launcher.
- `ntdll` (threadpool): a pipe closed while still waiting no longer crashes the program (Bongo Cat).
- `kernelbase`: keeps the graphics of Steam's browser in one process; separately it crashes.
- `win32u`: hides a Vulkan feature that doesn't work here.
- `wineboot`: programs don't start by themselves with Windows.
- `dwmapi`, `winemac.drv`: see-through overlay windows, and clicks that pass through them (Bongo Cat).

## A release

```bash
./release.sh <engine folder> <CodeWeavers' source file> <output folder>
```

This packs the app and writes `install.sh` with the version and checksum of that exact file. Upload everything in the output
folder to a GitHub release named `v<version>`. The install line always uses the newest release.

## Mods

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
