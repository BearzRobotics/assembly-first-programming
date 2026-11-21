#!/bin/bash
# fw_ghidra.sh FILE LANGUAGE BASE MODE [ENTRY...]   - Ghidra headless on a RAW firmware file (no headers: you must say the processor and the load address).
#   fw_ghidra.sh out/avr_fw.bin avr8:LE:16:atmega256 0 functions 0x0:reset
#   fw_ghidra.sh out/avr_fw.elf - - language           (an ELF names its own processor: use - for LANGUAGE and BASE)
# MODE is functions | strings | decompile:NAME | language. Written for Book 2, Chapter 26; needs Ghidra 12.2 (see Appendix B).
set -e
G=${GHIDRA_INSTALL_DIR:-/stuff/tools/ghidra}
[ -x "$G/support/analyzeHeadless" ] || { echo "fw_ghidra.sh: set GHIDRA_INSTALL_DIR" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
f=$(realpath "$1"); lang=$2; base=$3; shift 3
opts=()
[ "$lang" != "-" ] && opts+=(-processor "$lang" -loader BinaryLoader -loader-baseAddr "$base")
proj=$(mktemp -d); trap 'rm -rf "$proj"' EXIT
"$G/support/analyzeHeadless" "$proj" p -import "$f" "${opts[@]}" -scriptPath "$HERE/ghidra-scripts" -postScript ReFw.java "$@" -deleteProject 2>&1 \
 | awk '/^INFO  ReFw\.java> / { sub(/^INFO  ReFw\.java> /, ""); on = 1 }
        on { if ($0 ~ / \(GhidraScript\) *$/) { sub(/ \(GhidraScript\) *$/, ""); print; on = 0 } else print }'
