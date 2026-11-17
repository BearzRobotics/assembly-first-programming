#!/bin/bash
# analyzers.sh BINARY - import BINARY into a throwaway project with automatic analysis and list the analyzers that ran
# (the names in Ghidra's own timing table at the end of the headless log), sorted. Timings are not printed: they vary.
GHIDRA=${GHIDRA_INSTALL_DIR:-/stuff/tools/ghidra}
proj=$(mktemp -d); trap 'rm -rf "$proj"' EXIT
"$GHIDRA/support/analyzeHeadless" "$proj" p -import "$(realpath "$1")" 2>&1 \
  | sed -n 's/^    \(.*[^ ]\) *[0-9][0-9]*\.[0-9]* secs *$/\1/p' | sed 's/ *$//' | sort
