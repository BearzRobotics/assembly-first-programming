#!/bin/bash
# variants.sh - the same bug in the three build modes: how does each end? One row per scenario.
cd "$(dirname "$0")" || exit 2
printf '%-10s %-28s %-28s %-28s\n' scenario debug ReleaseSafe ReleaseFast
for s in index overflow unwrap divzero explicit segv; do
  row=()
  for v in debug safe fast; do
    st=$( ( ulimit -c 0; case $v in debug) b=zig-out/bin/fault;; safe) b=out/safe/bin/fault;; fast) b=out/fast/bin/fault;; esac; "$b" $s >/dev/null 2>&1; echo $? ) 2>/dev/null)
    if [ "$st" -gt 128 ]; then row+=("signal $(kill -l $((st - 128)))"); else row+=("exit $st"); fi
  done
  printf '%-10s %-28s %-28s %-28s\n' "$s" "${row[@]}"
done
