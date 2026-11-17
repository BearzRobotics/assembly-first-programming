#!/bin/sh
# fuzz.sh v1|v2 N: run the fuzzer; if the parser dies, show how, and which input did it
D=out/fuzz
mkdir -p $D
( ulimit -c 0; ./zig-out/bin/fuzznotes "$1" "$2" > $D/stdout.txt 2> $D/stderr.txt; echo $? > $D/rc )
rc=$(cat $D/rc)
cat $D/stdout.txt
if [ $rc -ne 0 ]; then
    grep -m1 -E 'panic|overflow|index out of bounds|outside' $D/stderr.txt | sed 's/^thread [0-9]* //'
    last=$(grep '^case ' $D/stderr.txt | tail -1)
    hex=$(echo "$last" | cut -d' ' -f3)
    echo "the last input before the crash: $last ($(( ${#hex} / 2 )) bytes)"
    echo "run again on that input alone:"
    ( ulimit -c 0; ./zig-out/bin/fuzznotes "$1" --hex "$hex" > $D/one.txt 2>&1; true ); grep -m1 -E 'panic|index|outside' $D/one.txt | sed 's/^thread [0-9]* //'
    echo "version 2 on the same input: $(./zig-out/bin/fuzznotes v2 --hex "$hex")"
fi
