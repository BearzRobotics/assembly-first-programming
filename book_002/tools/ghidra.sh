#!/bin/bash
# ghidra.sh - run Ghidra headless on one binary and print only what the script prints.
#   ghidra.sh BINARY functions            every function: address, size, name
#   ghidra.sh BINARY decompile main       Ghidra's pseudocode for one function (or an address: decompile 0x401136)
#   ghidra.sh BINARY strings              every defined string
# The analysis project is temporary. Ghidra is found through GHIDRA_INSTALL_DIR or a few usual places. Needs a JDK 25 (Appendix B of Book 2).
set -e
# Where is Ghidra? GHIDRA_INSTALL_DIR, else the first of a few usual places (a directory that contains support/analyzeHeadless).
GHIDRA=${GHIDRA_INSTALL_DIR:-}
if [ -z "$GHIDRA" ]; then
  for d in /stuff/tools/ghidra "$HOME"/ghidra* /opt/ghidra* /usr/share/ghidra "$(dirname "$(dirname "$(command -v ghidraRun 2>/dev/null)")" 2>/dev/null)"; do
    [ -x "$d/support/analyzeHeadless" ] && { GHIDRA=$d; break; }
  done
fi
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "ghidra.sh: Ghidra not found; set GHIDRA_INSTALL_DIR (Appendix B of Book 2)" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
bin=$(realpath "$1"); cmd=$2; shift 2
case $cmd in functions) script=ReListFunctions;; decompile) script=ReDecompile;; strings) script=ReListStrings;; *) echo "usage: ghidra.sh BINARY functions|decompile NAME|strings" >&2; exit 2;; esac
proj=$(mktemp -d)
trap 'rm -rf "$proj"' EXIT
"$GHIDRA/support/analyzeHeadless" "$proj" p -import "$bin" -scriptPath "$HERE/ghidra-scripts" -postScript "$script.java" "$@" -deleteProject 2>&1 \
  | awk '
      /^INFO  Re[A-Za-z]*\.java> / { sub(/^INFO  Re[A-Za-z]*\.java> /, ""); on = 1 }
      on { if ($0 ~ / \(GhidraScript\) *$/) { sub(/ \(GhidraScript\) *$/, ""); print; on = 0 } else print }'
