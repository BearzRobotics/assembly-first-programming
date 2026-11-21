#!/bin/bash
# gh.sh - Ghidra headless against this chapter's PERSISTENT project (ghidra-project/, untracked); prints only what the scripts print.
#   ./gh.sh import BINARY NAME       import BINARY as program NAME and analyze it (a minute or two for curl)
#   ./gh.sh run NAME SCRIPT [ARGS]   run Re<SCRIPT>.java (here, in ../../case-study/ghidra-scripts, or in ../../tools/ghidra-scripts) in program NAME;
#                                    changes the script makes (a rename, a new function) are SAVED in the project
# Only one Ghidra process may use the project at a time.
set -e
GHIDRA=${GHIDRA_INSTALL_DIR:-}
[ -n "$GHIDRA" ] || for d in /stuff/tools/ghidra "$HOME"/ghidra* /opt/ghidra*; do [ -x "$d/support/analyzeHeadless" ] && { GHIDRA=$d; break; }; done
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "gh.sh: set GHIDRA_INSTALL_DIR (Appendix B)" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
PROJ=$HERE/ghidra-project
SP="$HERE/ghidra-scripts;$HERE/../../case-study/ghidra-scripts;$HERE/../../tools/ghidra-scripts"
mkdir -p "$PROJ"
case $1 in
  import) bin=$(realpath "$2"); name=$3
          tmp=$(mktemp -d); cp "$bin" "$tmp/$name"
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -import "$tmp/$name" -overwrite >/dev/null 2>&1; rm -rf "$tmp" ;;
  run)    prog=$2; script=$3; shift 3
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -process "$prog" -noanalysis -scriptPath "$SP" -postScript "$script.java" "$@" 2>&1 \
          | awk '/^INFO  Re[A-Za-z]*\.java> /{sub(/^INFO  Re[A-Za-z]*\.java> /,""); on=1} on{ if ($0 ~ / \(GhidraScript\) *$/){sub(/ \(GhidraScript\) *$/,""); print; on=0} else print }' ;;
  *) echo "usage: gh.sh import BINARY NAME | run NAME SCRIPT [ARGS]" >&2; exit 2 ;;
esac
