#!/bin/bash
# gh.sh - run Ghidra headless against this chapter's PERSISTENT project (ghidra-project/, untracked), print only what the scripts print.
#   ./gh.sh import BINARY [NAME]        import BINARY (as NAME) and analyze it, replacing any earlier import
#   ./gh.sh run NAME SCRIPT [ARGS...]   run one script (this chapter's ghidra-scripts/, Chapter 6's, or book_002/tools/) in the saved program;
#                                       changes the script makes are saved
# GH_PROJECT overrides the project directory. Only one Ghidra process can use a project at a time.
set -e
GHIDRA=${GHIDRA_INSTALL_DIR:-}
[ -n "$GHIDRA" ] || for d in /stuff/tools/ghidra "$HOME"/ghidra* /opt/ghidra*; do [ -x "$d/support/analyzeHeadless" ] && { GHIDRA=$d; break; }; done
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "gh.sh: set GHIDRA_INSTALL_DIR" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
PROJ=${GH_PROJECT:-$HERE/ghidra-project}
SP="$HERE/ghidra-scripts;$HERE/../06-working-in-ghidra/ghidra-scripts;$HERE/../../tools/ghidra-scripts"
mkdir -p "$PROJ"
filter() {
  awk '
    /^INFO  Re[A-Za-z0-9]*\.java> / { sub(/^INFO  Re[A-Za-z0-9]*\.java> /, ""); on = 1 }
    on { if ($0 ~ / \(GhidraScript\) *$/) { sub(/ \(GhidraScript\) *$/, ""); print; on = 0 } else print }'
}
case $1 in
  import) bin=$(realpath "$2"); name=${3:-$(basename "$bin")}
          tmp=$(mktemp -d); cp "$bin" "$tmp/$name"
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -import "$tmp/$name" -overwrite >/dev/null 2>&1; rm -rf "$tmp" ;;
  run)    prog=$2; script=$3; shift 3
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -process "$prog" -noanalysis -scriptPath "$SP" -postScript "$script.java" "$@" 2>&1 | filter ;;
  *) echo "usage: gh.sh import BINARY [NAME] | run NAME SCRIPT [ARGS...]" >&2; exit 2 ;;
esac
