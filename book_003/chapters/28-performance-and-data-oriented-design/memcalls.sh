#!/bin/sh
# memcalls.sh NAME - memory system calls (mmap, munmap, brk, mremap) between the BEGIN and END markers of `perflab alloc NAME`
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT
strace -f -qq -e trace=mmap,munmap,brk,mremap,write -o "$D/t" ./zig-out/bin/perflab alloc "$1" >/dev/null 2>&1
awk -v name="$1" '
  /write\(2, "BEGIN\\n"/ { on = 1; next }
  /write\(2, "END\\n"/   { on = 0 }
  on && /mmap\(/   { mm++ }
  on && /munmap\(/ { mu++ }
  on && /brk\(/    { br++ }
  on && /mremap\(/ { mr++ }
  END { printf "%-6s between the markers: %d mmap, %d munmap, %d brk, %d mremap\n", name, mm, mu, br, mr }' "$D/t"
