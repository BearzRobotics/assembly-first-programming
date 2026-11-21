#!/bin/bash
# gh.sh - Ghidra headless against this chapter's PERSISTENT project (out/ghidra-project, untracked), print only what the scripts print.
#   ./gh.sh import BINARY NAME       import BINARY under the program name NAME and analyze it (1-3 minutes for curl)
#   ./gh.sh run NAME SCRIPT [ARGS]   run a Re*.java script on NAME (from this chapter's ghidra-scripts, Chapter 6's, or book_002/tools'); changes are NOT saved (GH_SAVE=1 saves them)
# Only one Ghidra process may use a project at a time. GH_PROJECT overrides the project directory.
set -e
GHIDRA=${GHIDRA_INSTALL_DIR:-}
[ -n "$GHIDRA" ] || for d in /stuff/tools/ghidra "$HOME"/ghidra* /opt/ghidra*; do [ -x "$d/support/analyzeHeadless" ] && { GHIDRA=$d; break; }; done
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "gh.sh: set GHIDRA_INSTALL_DIR (Appendix B)" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
PROJ=${GH_PROJECT:-$HERE/out/ghidra-project}
SP="$HERE/ghidra-scripts;$HERE/../06-working-in-ghidra/ghidra-scripts;$HERE/../../tools/ghidra-scripts"
mkdir -p "$PROJ"
filter() {
  awk '
    /^INFO  Re[A-Za-z]*\.java> / { sub(/^INFO  Re[A-Za-z]*\.java> /, ""); on = 1 }
    on { if ($0 ~ / \(GhidraScript\) *$/) { sub(/ \(GhidraScript\) *$/, ""); print; on = 0 } else print }'
}
case $1 in
  import) bin=$(realpath "$2"); name=$3
          tmp=$(mktemp -d); cp "$bin" "$tmp/$name"
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -import "$tmp/$name" -overwrite >/dev/null 2>&1; rm -rf "$tmp" ;;
  run)    prog=$2; script=$3; shift 3
          # -readOnly: what a script changes is NOT saved (every run starts from the same analysis); GH_SAVE=1 keeps the changes
          ro=-readOnly; [ -n "$GH_SAVE" ] && ro=
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -process "$prog" -noanalysis $ro -scriptPath "$SP" -postScript "$script.java" "$@" 2>&1 | filter ;;
  *) echo "usage: gh.sh import BINARY NAME | run NAME SCRIPT [ARGS]" >&2; exit 2 ;;
esac
