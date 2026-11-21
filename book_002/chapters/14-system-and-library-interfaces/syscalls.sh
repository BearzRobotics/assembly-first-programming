#!/bin/bash
# syscalls.sh BINARY - list every SYSCALL instruction of a binary with the call number loaded before it (Ghidra headless).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
GHIDRA=${GHIDRA_INSTALL_DIR:-}
[ -n "$GHIDRA" ] || for d in /stuff/tools/ghidra "$HOME"/ghidra* /opt/ghidra*; do [ -x "$d/support/analyzeHeadless" ] && { GHIDRA=$d; break; }; done
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "syscalls.sh: set GHIDRA_INSTALL_DIR (Appendix B)" >&2; exit 2; }
table=$(mktemp); proj=$(mktemp -d); trap 'rm -rf "$table" "$proj"' EXIT
"$HERE/syscall-table.sh" > "$table"
"$GHIDRA/support/analyzeHeadless" "$proj" p -import "$(realpath "$1")" -scriptPath "$HERE/ghidra-scripts" -postScript ReSyscalls.java "$table" -deleteProject 2>&1 \
  | awk '/^INFO  Re[A-Za-z]*\.java> /{sub(/^INFO  Re[A-Za-z]*\.java> /,""); on=1} on{ if ($0 ~ / \(GhidraScript\) *$/){sub(/ \(GhidraScript\) *$/,""); print; on=0} else print }'
