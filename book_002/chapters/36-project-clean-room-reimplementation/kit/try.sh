#!/bin/sh
# try.sh [OPTIONS...] -- LINE [LINE...]   run the target on the lines (one per argument, each followed by a newline) and print what it did: the analyst's experiment, in one command.
#   kit/try.sh -p 2 -- 2.675 0.125        prints:  args: -p 2 / in: 2.675 -> out: 2.68 ...
cd "$(dirname "$0")/.." || exit 1
ARGS=""; while [ $# -gt 0 ] && [ "$1" != "--" ]; do ARGS="$ARGS $1"; shift; done; [ "$1" = "--" ] && shift
INPUT=$(for l in "$@"; do printf '%s\n' "$l"; done)
OUT=$(printf '%s\n' "$INPUT" | out/fmtnum $ARGS 2>&1); RC=$?
echo "args:$ARGS"; printf '%s\n' "$INPUT" | while IFS= read -r l; do echo "  in:  [$l]"; done; echo "$OUT" | while IFS= read -r l; do echo "  out: [$l]"; done; echo "  exit: $RC"
