#!/bin/sh
# peconst.sh REGEX: the constants of mingw-w64's winnt.h (the Windows SDK header, as redistributed by mingw-w64) whose names match REGEX.
grep -E "^#define[[:space:]]+($1)[[:space:]]" /usr/share/mingw-w64/include/winnt.h | sed -E 's/^#define[[:space:]]+([A-Za-z0-9_]+)[[:space:]]+([^[:space:]]+).*/\1 \2/' | awk '{printf "%-44s %s\n",$1,$2}'
