#!/bin/bash
# trace.sh names|count|calls PROGRAM [ARGS...]   - run PROGRAM under strace (output discarded) and report its system calls.
#   names : the call names in order, one per line      count : how many system calls     calls NAME : the lines for one call name
# Addresses and pids are removed so that the output is the same on every run.
mode=$1; shift
want=""; [ "$mode" = calls ] && { want=$1; shift; }
f=$(mktemp); trap 'rm -f "$f"' EXIT
strace -o "$f" "$@" >/dev/null 2>&1
grep -E '^[a-z_0-9]+\(' "$f" > "$f.calls"
case $mode in
  names) sed 's/(.*//' "$f.calls" ;;
  count) wc -l < "$f.calls" ;;
  calls) grep "^$want(" "$f.calls" | sed 's/ *= / = /' ;;
esac
rm -f "$f.calls"
