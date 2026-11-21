#!/bin/sh
# winerun.sh PROGRAM.exe [ARGS]: run a Windows program under Wine in a PRIVATE prefix (out/prefix), never in ~/.wine.
# Wine is a compatibility layer, not Windows: what it prints is what Wine's reimplementation of the Windows API did.
# The first call creates the prefix (about half a minute). WINEDEBUG defaults to -all (silent); set it for traces.
HERE=$(cd "$(dirname "$0")" && pwd)
# Headless: Wine gets a virtual X display (xvfb-run) so that no window ever appears on your desktop; without xvfb-run, the display
# drivers are switched off instead. WINEPREFIX may be set by the caller; the default is a private prefix in out/.
export WINEPREFIX=${WINEPREFIX:-$HERE/out/prefix} WINEARCH=win64 WINEDLLOVERRIDES=winemenubuilder.exe=d
if command -v xvfb-run >/dev/null 2>&1; then XV="xvfb-run -a"; else XV=; unset DISPLAY WAYLAND_DISPLAY; WINEDLLOVERRIDES="$WINEDLLOVERRIDES;winex11.drv=;winewayland.drv="; fi
export WINEDLLOVERRIDES
[ -d "$WINEPREFIX/drive_c" ] || WINEDEBUG=-all timeout 180 $XV wineboot -i >/dev/null 2>&1
WINEDEBUG=${WINEDEBUG:--all}; export WINEDEBUG
exec timeout ${WINE_TIMEOUT:-300} $XV wine "$@"
