#!/bin/sh
# elfconst.sh REGEX: the constants of /usr/include/elf.h whose names match REGEX (anchored), as "NAME = value".
grep -E "^#define[[:space:]]+($1)[[:space:]]" /usr/include/elf.h | sed -E 's/^#define[[:space:]]+([A-Za-z0-9_]+)[[:space:]]+([^[:space:]]+).*/\1 = \2/' | awk '{printf "%-22s %s %s\n",$1,$2,$3}'
