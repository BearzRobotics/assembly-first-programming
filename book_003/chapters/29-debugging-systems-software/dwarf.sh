#!/bin/bash
# dwarf.sh language|sections - what debug information the three builds of `fault` carry.
cd "$(dirname "$0")" || exit 2
case $1 in
  language) llvm-dwarfdump --debug-info zig-out/bin/fault 2>/dev/null | grep -m2 -E 'DW_AT_(language|producer)' | tr -s '\t ' ' ' | sed 's/^ //' ;;
  sections)
    for v in "debug zig-out" "safe out/safe" "fast out/fast"; do set -- $v
      list=$(readelf -SW "$2/bin/fault" | grep -oE '\.debug_[a-z_]+' | sed 's/\.debug_//' | sort | tr '\n' ' ')
      printf '%-6s %2d sections: %s\n' "$1" "$(echo $list | wc -w)" "$list"
    done ;;
  *) echo "usage: dwarf.sh language|sections"; exit 2 ;;
esac
