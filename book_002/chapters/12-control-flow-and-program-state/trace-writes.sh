#!/bin/bash
# trace-writes.sh DISPATCH [OFFSET] - find out what writes a state variable WITHOUT knowing the function that does it.
# Stop at the first dispatch (DISPATCH: the address of the `cmp eax,0xf` of the switch, with a star and the PIE base 0x555555554000 added),
# (URL=closed fetches from a port nobody listens on, to see the error path) take the structure pointer from rbx there, put a hardware watchpoint on the 4 bytes at rbx+OFFSET (default 8, where the switch
# reads its state from) and print every value written, with the address of the instruction after the store.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
CURL=${CURL:-$HERE/../../case-study/out/stripped/src/curl}
BREAK=$1; OFF=${2:-8}
work=$(mktemp -d); trap 'kill $srv 2>/dev/null; rm -rf "$work"' EXIT
echo "hello from the lab server" > "$work/hello.txt"
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
if [ "$URL" != closed ]; then
  (cd "$work" && exec python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1) & srv=$!
  for i in $(seq 50); do (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 0.1; done
fi
cat > "$work/trace.gdb" <<GDB
set debuginfod enabled off
set pagination off
set confirm off
break $BREAK
run
delete 1
watch -l *(int *)(\$rbx + $OFF)
commands
silent
printf "WRITE %d at %#lx\n", *(int *)(\$rbx + $OFF), \$pc
continue
end
continue
GDB
timeout 120 gdb -batch -x "$work/trace.gdb" --args "$CURL" -s -o /dev/null "http://127.0.0.1:$PORT/hello.txt" 2>&1 | sed -n 's/^WRITE //p' | grep ' at 0x5555'
