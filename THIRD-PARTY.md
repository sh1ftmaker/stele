# What's inside Stele

Stele is free. It carries these parts, made by other people. Their license texts are in [licenses](licenses) and inside the
app, in `Stele.app/Contents/Resources/licenses`. Stele isn't made or endorsed by any of them, or by Valve.

## The Windows engine

| Part | What it does | License | Source code |
|---|---|---|---|
| Wine 11, from CodeWeavers' CrossOver 26.3.0 | Runs Windows programs | LGPL 2.1 or later | [CodeWeavers' file](https://media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz) plus [uncork.patch](engine/uncork.patch). The two put together are attached to every release as `wine-source-for-stele`. |
| Wine Mono 10.4.1 | Runs .NET programs | MIT, LGPL and others, listed in its source | [WineHQ](https://dl.winehq.org/wine/wine-mono/10.4.1/) |
| Wine Gecko 2.47.4 | Shows web pages inside programs | MPL 2.0 | [WineHQ](https://dl.winehq.org/wine/wine-gecko/2.47.4/) |

Stele uses CodeWeavers' published source code, not the CrossOver app they sell. If you want support, or a launcher with years
of testing behind it, [buy CrossOver](https://www.codeweavers.com/crossover): it pays the people who make most of this possible.

## Graphics

| Part | License | Source code |
|---|---|---|
| DXMT v0.80 (commit 7c8dee1) | LGPL 2.1 or later | [3Shain/dxmt](https://github.com/3Shain/dxmt/tree/7c8dee1c2d73415301ceb7d1fa810861cef4cd67) |
| DXVK and D9VK v3.1.1-async | zlib | [Sikarugir-App/dxvk](https://github.com/Sikarugir-App/dxvk), [Sikarugir-App/d9vk](https://github.com/Sikarugir-App/d9vk) |
| MoltenVK 1.4.1 | Apache 2.0 | [KhronosGroup/MoltenVK](https://github.com/KhronosGroup/MoltenVK) |
| KosmicKrisp, from Mesa 26.3 | MIT | [Mesa](https://gitlab.freedesktop.org/mesa/mesa) |
| Vulkan Loader | Apache 2.0 | [KhronosGroup/Vulkan-Loader](https://github.com/KhronosGroup/Vulkan-Loader) |
| D3DMetal 4, from Apple's Game Porting Toolkit | Apple's own | Closed. Stele doesn't change it, and passes it on for non-commercial use only. Apple's terms are in `engine/graphics/d3dmetal/License.rtf` inside the app; using Stele means accepting them. |

## Sound, video and everything else

These are the ready-made Mac builds from the [Sikarugir](https://github.com/Sikarugir-App) project, which also publishes
[their source code](https://github.com/Sikarugir-App/Sikarugir-foss-sources).

- **GStreamer 1.28.1** with FFmpeg and its other helpers: LGPL 2.1 or later, and compatible licenses.
  [GStreamer's source](https://gstreamer.freedesktop.org/src/), [build recipes](https://github.com/Sikarugir-App/cerbero).
  The add-ons under the plain GPL are taken out (see [make-shareable.sh](engine/make-shareable.sh)).
- **GnuTLS 3.8.13, libtasn1, libintl, libiconv:** LGPL 2.1 or later. **Nettle, GMP, libunistring, libidn2:** LGPL 3 or later.
- **SDL 3.4.8 and sdl2-compat, zlib, libpng:** zlib-style licenses. **FreeType:** FreeType License.
- **ICU, libxml2, libxslt, libffi, Brotli, Zstandard, LZ4, bzip2, p11-kit, libpcap, libinotify:** MIT, BSD and similar licenses.
  **liblzma:** public domain.

Something missing or wrong here? Please [open an issue](https://github.com/sh1ftmaker/stele/issues) and it gets fixed.
