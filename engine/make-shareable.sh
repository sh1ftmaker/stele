#!/bin/bash
# Takes parts out of an engine that Stele doesn't use and that would put other terms on everyone who gets a copy:
# GStreamer's GPL-only DVD, AC-3, DTS and video-writing add-ons (FFmpeg already plays those sounds), GnuTLS's GPL-only
# OpenSSL lookalike, and a framework that belongs to Sikarugir's own launcher.
#   make-shareable.sh <engine folder>
set -euo pipefail
cd "$1"; [ -x lib/wine/x86_64-unix/wine ] || { echo "No engine in $1" >&2; exit 1; }
gst=lib/GStreamer.framework/Versions/1.0/lib
rm -rf lib/SikarugirSdk.framework lib/libgnutls-openssl*.dylib "$gst/frei0r-1"
rm -f "$gst"/lib{x264,x265,a52,dca,dvdread,dvdnav}.*dylib
rm -f "$gst"/gstreamer-1.0/libgst{x264,x265,a52dec,dtsdec,dvdread,resindvd,frei0r}.dylib
left="$(find lib -type f \( -name '*.dylib' -o -name '*.so' -o -name GStreamer \) -print0 | xargs -0 -n40 otool -L |
  grep -E '^\s.*(x264|x265|liba52|libdca|dvdread|dvdnav|gnutls-openssl|frei0r|SikarugirSdk)' || true)"
[ -z "$left" ] || { printf 'Something still needs a removed part:\n%s\n' "$left" >&2; exit 1; }
