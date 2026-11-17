#!/bin/sh
# windbg_ran.sh: the WinDbg/cdb commands that appear in the stored transcripts of real Windows 11 runs (Chapters 15, 18, 19, 20, 21).
cd "$(dirname "$0")/../../chapters" || exit 1
grep -rhoE "cdb [^|]*-c '[^']*'|0:000> .*" 15-*/vm 18-*/transcripts 19-*/transcripts 20-*/transcripts 21-*/windows 2>/dev/null |
  sed -E "s/^cdb .*-c '//; s/'\$//; s/^0:000> //" | tr ';' '\n' | sed -E 's/^ +//' | awk '{print $1}' | grep -E '^[.!]?[a-z]+$' | sort -u | tr '\n' ' ' | fold -s -w 90
echo
