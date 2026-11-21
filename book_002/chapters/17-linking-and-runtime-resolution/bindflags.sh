#!/bin/bash
# bindflags.sh PROGRAM...: does the dynamic section ask for bind-now? (§17.5)
for f in "$@"; do
  echo "$f: $(readelf -d "$f" | grep -c 'BIND_NOW') BIND_NOW, $(readelf -d "$f" | grep -c 'Flags:.*NOW') NOW"
done
