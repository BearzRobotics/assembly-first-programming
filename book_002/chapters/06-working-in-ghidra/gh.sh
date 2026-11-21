#!/bin/bash
# gh.sh - run Ghidra headless against the chapter's PERSISTENT project (ghidra-project/, untracked), print only what the scripts print.
#   ./gh.sh import BINARY [-noanalysis]       import BINARY into the project (replacing any earlier import) and, by default, analyze it
#   ./gh.sh run BINARYNAME SCRIPT [ARGS...]   run one script (a Re*.java from here or from book_002/tools/ghidra-scripts) in the saved program;
#                                             changes the script makes are saved
#   ./gh.sh log BINARY                        import with analysis and show the raw log (the analyzers that ran)
set -e
GHIDRA=${GHIDRA_INSTALL_DIR:-/stuff/tools/ghidra}
HERE=$(cd "$(dirname "$0")" && pwd)
PROJ=$HERE/ghidra-project
SP="$HERE/ghidra-scripts;$HERE/../../tools/ghidra-scripts"
mkdir -p "$PROJ"
filter() {
  awk '
    /^INFO  Re[A-Za-z]*\.java> / { sub(/^INFO  Re[A-Za-z]*\.java> /, ""); on = 1 }
    on { if ($0 ~ / \(GhidraScript\) *$/) { sub(/ \(GhidraScript\) *$/, ""); print; on = 0 } else print }'
}
case $1 in
  import) bin=$(realpath "$2"); shift 2
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -import "$bin" -overwrite "$@" >/dev/null 2>&1 ;;
  log)    bin=$(realpath "$2")
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -import "$bin" -overwrite 2>&1 ;;
  run)    prog=$2; script=$3; shift 3
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -process "$prog" -noanalysis -scriptPath "$SP" -postScript "$script.java" "$@" 2>&1 | filter ;;
  *) echo "usage: gh.sh import|log|run ..." >&2; exit 2 ;;
esac
