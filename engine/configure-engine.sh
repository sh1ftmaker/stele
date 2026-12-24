#!/bin/bash
# Configures the Wine build inside a work folder laid out like this:
#   cxsrc/sources/wine (CrossOver source with uncork.patch applied), deps/lib, hdr/, build/
#   configure-engine.sh <work folder>
set -e
S="$1"
H=$S/hdr; GST=$H/gst/gstreamer/1.28.10_2/include/gstreamer-1.0
GL="$S/deps/lib/GStreamer.framework/Versions/1.0/lib"
export PATH=/opt/homebrew/opt/bison/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin
export MACOSX_DEPLOYMENT_TARGET=14.0 PKG_CONFIG=/usr/bin/false
export CC="ccache clang -arch x86_64" CXX="ccache clang++ -arch x86_64"
export x86_64_CC="ccache x86_64-w64-mingw32-gcc" i386_CC="ccache i686-w64-mingw32-gcc"
export CFLAGS="-O2 -g0 -Wno-deprecated-declarations -Wno-incompatible-pointer-types" CROSSCFLAGS="-O2 -g0"
# Without this, 32-bit code uses x87 math, which Rosetta runs so slowly that games lag and their sound breaks up.
export i386_CFLAGS="-O2 -g0 -msse2 -mfpmath=sse"
export LDFLAGS="-L$S/deps/lib -Wl,-rpath,@loader_path/../.. -Wl,-headerpad_max_install_names"
export FREETYPE_CFLAGS="-I$S/cxsrc/sources/freetype/include" FREETYPE_LIBS="-lfreetype"
export GNUTLS_CFLAGS="-I$H/gnutls/gnutls/3.8.14/include" GNUTLS_LIBS="-lgnutls"
export SDL2_CFLAGS="-I$H/sdl2/sdl2-compat/2.32.76/include/SDL2 -I$H/sdl2/sdl2-compat/2.32.76/include" SDL2_LIBS="-lSDL2"
export GSTREAMER_CFLAGS="-I$GST -I/opt/homebrew/opt/glib/include/glib-2.0 -I/opt/homebrew/opt/glib/lib/glib-2.0/include"
export GSTREAMER_LIBS="-L$GL -lgstvideo-1.0 -lgstaudio-1.0 -lgsttag-1.0 -lgstbase-1.0 -lgstreamer-1.0 -lgobject-2.0 -lglib-2.0"
export ac_cv_lib_soname_freetype=@rpath/libfreetype.6.dylib ac_cv_lib_soname_gnutls=@rpath/libgnutls.30.dylib
export ac_cv_lib_soname_SDL2=@rpath/libSDL2-2.0.0.dylib ac_cv_lib_soname_MoltenVK=@rpath/libMoltenVK.dylib ac_cv_lib_soname_vulkan=@rpath/libMoltenVK.dylib
cd $S/build
$S/cxsrc/sources/wine/configure -C --build=x86_64-apple-darwin23 --prefix=/opt/uncork --enable-archs=i386,x86_64 --disable-tests \
  --with-mingw --with-freetype --with-gnutls --with-sdl --with-gstreamer --with-vulkan --with-coreaudio --with-cups \
  --without-x --without-ffmpeg --without-fontconfig --without-gettext --without-inotify --without-krb5 --without-gssapi --without-netapi \
  --without-pcsclite --without-sane --without-gphoto --without-usb --without-opencl --without-dbus --without-wayland --without-pcap
