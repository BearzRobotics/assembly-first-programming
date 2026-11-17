#!/bin/bash
# gh.sh - Ghidra headless against the case study's persistent project (out/ghidra-project, untracked).
#   ./gh.sh import BINARY NAME      import BINARY under the program name NAME and analyze it (1-3 minutes for curl)
#   ./gh.sh run NAME SCRIPT [ARG]   run ghidra-scripts/SCRIPT.java (or one of book_002/tools/ghidra-scripts) on NAME; print what it prints
set -e
GHIDRA=${GHIDRA_INSTALL_DIR:-}
[ -n "$GHIDRA" ] || for d in /stuff/tools/ghidra "$HOME"/ghidra* /opt/ghidra*; do [ -x "$d/support/analyzeHeadless" ] && { GHIDRA=$d; break; }; done
[ -x "$GHIDRA/support/analyzeHeadless" ] || { echo "gh.sh: set GHIDRA_INSTALL_DIR" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
PROJ=${GH_PROJECT:-$HERE/out/ghidra-project}   # set GH_PROJECT to use a private project (only one Ghidra process may use a project at a time)
SP="$HERE/ghidra-scripts;$HERE/../tools/ghidra-scripts"
mkdir -p "$PROJ"
case $1 in
  import) bin=$(realpath "$2"); name=$3
          tmp=$(mktemp -d); cp "$bin" "$tmp/$name"
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -import "$tmp/$name" -overwrite >/dev/null 2>&1; rm -rf "$tmp" ;;
  run)    prog=$2; script=$3; shift 3
          "$GHIDRA/support/analyzeHeadless" "$PROJ" p -process "$prog" -noanalysis -scriptPath "$SP" -postScript "$script.java" "$@" 2>&1 \
          | awk '/^INFO  Re[A-Za-z]*\.java> /{sub(/^INFO  Re[A-Za-z]*\.java> /,""); on=1} on{ if ($0 ~ / \(GhidraScript\) *$/){sub(/ \(GhidraScript\) *$/,""); print; on=0} else print }' ;;
  *) echo "usage: gh.sh import BINARY NAME | run NAME SCRIPT [ARG]" >&2; exit 2 ;;
esac
