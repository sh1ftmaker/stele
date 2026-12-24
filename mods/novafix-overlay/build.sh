#!/bin/bash
# Builds novafix-overlay.asi. Needs Homebrew's mingw-w64.
set -euo pipefail; cd "$(dirname "$0")"
i686-w64-mingw32-gcc -O2 -msse2 -mfpmath=sse -Wall -Wextra -Wno-unused-parameter -Wno-cast-function-type -shared -static-libgcc -s -o novafix-overlay.asi novafix-overlay.c -lkernel32
i686-w64-mingw32-objdump -p novafix-overlay.asi | grep -E 'DLL Name|NovaFixPlugin'
