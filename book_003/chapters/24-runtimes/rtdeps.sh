#!/bin/sh
# rtdeps.sh PROGRAM... - what does each program depend on at run time?  (static analysis only: nothing is executed)
printf '%-14s %-5s %-12s %-34s %s\n' program type interpreter needed 'imports'
for f in "$@"; do
  type=$(readelf -hW "$f" | awk '/Type:/ {print $2}')
  interp=$(readelf -lW "$f" | sed -n 's/.*Requesting program interpreter: \(.*\)\]/\1/p' | sed 's#.*/##')
  needed=$(readelf -dW "$f" | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p' | tr '\n' ' ')
  imports=$(nm -D --undefined-only "$f" 2>/dev/null | wc -l)
  printf '%-14s %-5s %-12s %-34s %s\n' "$(basename "$f")" "$type" "${interp:--}" "${needed:--}" "$imports"
done
