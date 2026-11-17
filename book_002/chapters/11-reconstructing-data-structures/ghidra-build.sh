#!/bin/bash
# ghidra-build.sh - build the two untracked Ghidra projects of this chapter (a few minutes: the curl import is the slow part)
#   ghidra-project/   lab (untouched), lab-found (findings.sh applied)
#   ghidra-curl/      curl (the stripped case-study build) with findings; the "before" decompilations are saved first in out/
set -e
cd "$(dirname "$0")"
rm -rf ghidra-project ghidra-curl; mkdir -p ghidra-project ghidra-curl out
./gh.sh import out/lab lab
./gh.sh import out/lab lab-found
./findings.sh lab-found > /dev/null
export GH_PROJECT=$PWD/ghidra-curl
./gh.sh import out/curl-stripped curl
./gh.sh run curl ReDecompile 0x14b8d0 > out/curl-before-slist.txt
./gh.sh run curl ReDecompile 0x12eb00 > out/curl-before-hash.txt
./gh.sh run curl ReDecompile 0x12e880 > out/curl-before-add.txt
./curl-findings.sh > /dev/null
touch ghidra-project/.built ghidra-curl/.built
