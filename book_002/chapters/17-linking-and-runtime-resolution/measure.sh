#!/bin/bash
# measure.sh PROGRAM...: link kind, size, NEEDED entries and symbols of each program (§17.2)
for f in "$@"; do
  kind=$(file -b "$f" | grep -o -E '(statically|dynamically) linked')
  echo "$f: $kind, $(stat -c %s "$f") bytes, $(readelf -d "$f" 2>/dev/null | grep -c NEEDED) NEEDED, $(nm "$f" | wc -l) symbols"
done
