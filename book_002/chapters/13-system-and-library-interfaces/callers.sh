#!/bin/bash
# callers.sh BINARY FUNCTION - every call to FUNCTION and the constant loaded into EDI before it (Ghidra headless).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
GHIDRA=${GHIDRA_INSTALL_DIR:-}
[ -n "$GHIDRA" ] || for d in /stuff/tools/ghidra "$HOME"/ghidra* /opt/ghidra*; do [ -x "$d/support/analyzeHeadless" ] && { GHIDRA=$d; break; }; done
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "callers.sh: set GHIDRA_INSTALL_DIR (Appendix B)" >&2; exit 2; }
table=$(mktemp); proj=$(mktemp -d); trap 'rm -rf "$table" "$proj"' EXIT
"$HERE/syscall-table.sh" > "$table"
"$GHIDRA/support/analyzeHeadless" "$proj" p -import "$(realpath "$1")" -scriptPath "$HERE/ghidra-scripts" -postScript ReCallers.java "$2" "$table" -deleteProject 2>&1 \
  | awk '/^INFO  Re[A-Za-z]*\.java> /{sub(/^INFO  Re[A-Za-z]*\.java> /,""); on=1} on{ if ($0 ~ / \(GhidraScript\) *$/){sub(/ \(GhidraScript\) *$/,""); print; on=0} else print }'
