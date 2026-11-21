#!/bin/bash
# wgdb.sh SCRIPT.gdb PROGRAM.exe [ARGS...]
# Debug a Windows program with GDB. Wine's debugger can act as a gdbserver ("winedbg --gdb --no-start"): Wine starts the process and
# waits; GDB connects to it, reads the DWARF debug information of the PE file, and runs SCRIPT.  The program's own standard output does not appear
# (the debuggee does not inherit it here): print what you need from inside GDB. Run in a private Wine prefix (out/prefix). This is GDB talking to Wine's compatibility layer, not to Windows.
# Output is normalised so that it can be pinned: stack and Wine-library addresses become <stack> and <wine>.
HERE=$(cd "$(dirname "$0")" && pwd)
# Headless: Wine gets a virtual X display (xvfb-run) so that no window ever appears on your desktop; without xvfb-run, the display
# drivers are switched off instead. WINEPREFIX may be set by the caller; the default is a private prefix in out/.
export WINEPREFIX=${WINEPREFIX:-$HERE/out/prefix} WINEARCH=win64 WINEDLLOVERRIDES=winemenubuilder.exe=d
if command -v xvfb-run >/dev/null 2>&1; then XV="xvfb-run -a"; else XV=; unset DISPLAY WAYLAND_DISPLAY; WINEDLLOVERRIDES="$WINEDLLOVERRIDES;winex11.drv=;winewayland.drv="; fi
export WINEDLLOVERRIDES
export WINEDEBUG=-all
[ -d "$WINEPREFIX/drive_c" ] || timeout 180 $XV wineboot -i >/dev/null 2>&1
script=$(realpath "$1"); exe=$(realpath "$2"); shift 2
log=$(mktemp)
timeout 300 $XV winedbg --gdb --no-start "$exe" "$@" >"$log" 2>&1 &
wpid=$!
port=
for _ in $(seq 1 150); do
  port=$(tr -d '\r' < "$log" | sed -n 's/^target remote localhost:\([0-9]*\)$/\1/p')
  [ -n "$port" ] && break
  sleep 0.2
done
[ -n "$port" ] || { echo "wgdb.sh: winedbg did not start a gdbserver" >&2; cat "$log" >&2; exit 1; }
cd "$(dirname "$exe")"
timeout 120 gdb -q -batch -nx -ex 'set debuginfod enabled off' -ex 'set pagination off' -ex 'set confirm off' -ex 'set width 0' \
    -ex "target remote localhost:$port" -x "$script" "$exe" 2>&1 \
  | grep -v -E '^warning: (remote target|Could not load shared)|^Use the "info sharedlibrary"|^Do you need "set solib|^0x[0-9a-f]+ in process_breakpoint|^   from /usr/lib' \
  | sed -E 's|/[^ ]*/out/|out/|g; s|/usr/lib/[^ ]*/x86_64-windows/|<winelib>/|g; s/0x0*7ff[0-9a-f]{9,}/<stack>/g; s/0x0*6ff[0-9a-f]{9,}/<wine>/g; s/(<stack>|<wine>) +[0-9]+/\1/'
for _ in $(seq 1 50); do kill -0 "$wpid" 2>/dev/null || break; sleep 0.2; done
kill "$wpid" 2>/dev/null; wait "$wpid" 2>/dev/null
rm -f "$log"
