#!/bin/bash
# rulecheck.sh DATA... - for each DATA string, write it to a file, pack it with the stripped writer, and print the method byte it chose
# (a file with one entry named "d": the method byte is at offset 16 + 1 + 1 = 18).
cd "$(dirname "$0")"
mkdir -p out/rule
for s in "$@"; do
  printf '%s' "$s" > out/rule/d
  ./out/zpkw out/rule/d.zpk out/rule/d
  printf '%-10s raw %2d  method %s  stored %2d\n' "$s" "${#s}" "$(xxd -s 18 -l 1 -p out/rule/d.zpk)" "$(( $(stat -c %s out/rule/d.zpk) - 16 - 1 - 1 - 1 - 12 ))"
done
