#!/bin/sh
# regdemo.sh - the same four reg.exe commands as transcripts/windows-reg.txt, run under Wine (its own reg.exe and its own registry in the
# private prefix). Output format: "$ command", the tool's output with blank lines removed, and the exit status.
HERE=$(cd "$(dirname "$0")" && pwd)
echo "reg.exe under Wine (private prefix):"
for c in 'add HKCU\Software\BookTwo\Demo /v Answer /t REG_DWORD /d 42 /f' 'query HKCU\Software\BookTwo\Demo' 'delete HKCU\Software\BookTwo /f' 'query HKCU\Software\BookTwo'; do
  echo "\$ reg $c"
  out=$("$HERE/winerun.sh" reg $c 2>&1); st=$?
  echo "$out" | tr -d '\r' | grep -v '^[[:space:]]*$' | sed 's/^reg: //'
  echo "status $st"
done
