#!/bin/bash
# record-sample.sh FILE - print the facts you must record before analyzing a sample: what it is, its hash and size,
# when you recorded it, and the versions of the tools that will make the claims. Paste the output at the top of the log.
f=${1:?usage: record-sample.sh FILE}
[ -f "$f" ] || { echo "record-sample.sh: no such file: $f" >&2; exit 1; }
echo "file:     $(basename "$f")"
echo "sha256:   $(sha256sum "$f" | cut -d' ' -f1)"
echo "size:     $(stat -c %s "$f") bytes"
echo "type:     $(file -b "$f" | cut -d, -f1-3)"
echo "recorded: $(date -u +%Y-%m-%dT%H:%MZ)"
echo "tools:    $(gdb --version | head -1); $(objdump --version | head -1); $(file --version | head -1)"
