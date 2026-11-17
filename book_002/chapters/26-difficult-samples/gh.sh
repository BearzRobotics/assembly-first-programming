#!/bin/bash
# gh.sh BINARY SCRIPT [ARGS...] - run one of this chapter's Ghidra scripts (ghidra-scripts/) or Book 2's (book_002/tools/ghidra-scripts/) on BINARY with a
# temporary project, and print what the script prints. Needs Ghidra 12.2 (GHIDRA_INSTALL_DIR; see Appendix B). About 25 s for the static programs.
set -e
G=${GHIDRA_INSTALL_DIR:-/stuff/tools/ghidra}
[ -x "$G/support/analyzeHeadless" ] || { echo "gh.sh: set GHIDRA_INSTALL_DIR" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
bin=$(realpath "$1"); script=$2; shift 2
proj=$(mktemp -d); trap 'rm -rf "$proj"' EXIT
"$G/support/analyzeHeadless" "$proj" p -import "$bin" -scriptPath "$HERE/ghidra-scripts;$HERE/../../tools/ghidra-scripts" -postScript "$script.java" "$@" -deleteProject 2>&1 \
 | awk -v s="$script" 'index($0, "INFO  " s ".java> ") == 1 { sub(/^INFO  [A-Za-z]*\.java> /, ""); on = 1 }
        on { if ($0 ~ / \(GhidraScript\) *$/) { sub(/ \(GhidraScript\) *$/, ""); print; on = 0 } else print }'
