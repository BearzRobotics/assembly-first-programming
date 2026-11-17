#!/bin/bash
# trace-states.sh BREAK STATE_REG - fetch a file from a throw-away local web server with the case study's curl under gdb, stop every time
# BREAK is reached, and print the value of STATE_REG (a register: esi) each time. Prints one number per line: the sequence of values.
#   BREAK is an address with a star (*0x55555558ad40, the stripped PIE build, ASLR off as gdb does by default) or a function name (mstate).
#   Which binary: CURL (default: the case study's symbol build if BREAK is a name, else the stripped build).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
CASE=$HERE/../../case-study/out
BREAK=$1; REG=${2:-esi}
case $BREAK in \**) CURL=${CURL:-$CASE/stripped/src/curl} ;; *) CURL=${CURL:-$CASE/sym/src/curl} ;; esac
work=$(mktemp -d); trap 'kill $srv 2>/dev/null; rm -rf "$work"' EXIT
echo "hello from the lab server" > "$work/hello.txt"
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
(cd "$work" && exec python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1) & srv=$!
for i in $(seq 50); do (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 0.1; done
cat > "$work/trace.gdb" <<GDB
set debuginfod enabled off
set pagination off
set confirm off
set verbose off
break $BREAK
commands
silent
printf "STATE %d\n", \$$REG
continue
end
run
GDB
timeout 120 gdb -batch -x "$work/trace.gdb" --args "$CURL" -s -o /dev/null "http://127.0.0.1:$PORT/hello.txt" 2>&1 | sed -n 's/^STATE //p'
