#!/bin/bash
# ci/ci.sh - everything a change must pass. Run it from anywhere; it prints PASS or FAIL for each step and exits 1 if any failed.
# The same file runs on a developer's machine and in the workflow of ci/ci.yml: CI is a script you can run, not a place you push to.
cd "$(dirname "$0")/.." || exit 2
fail=0
step() {                      # step NAME COMMAND...
  local name=$1; shift
  if out=$("$@" 2>&1); then echo "PASS $name"; else echo "FAIL $name"; echo "$out" | tail -8 | sed 's/^/     /'; fail=1; fi
}
step "formatting (zig fmt --check)"       zig build fmt
step "build"                              zig build
step "unit tests"                         zig build test
step "generated API docs"                 bash -c 'zig build docs && test -s zig-out/docs/index.html && tar tf zig-out/docs/sources.tar | grep -q "tally/tally.zig"'
step "doc comment coverage = 100%"        python3 -I tools/doccov.py src/tally.zig src/capi.zig
step "examples in the docs compile"       python3 -I tools/examples.py docs/user-guide.md
step "relative links"                     python3 -I tools/linkcheck.py README.md docs/*.md docs/adr/*.md CHANGELOG.md
step "docs agree with the code"           python3 -I tools/synccheck.py
step "decision records"                   python3 -I tools/adrcheck.py docs/adr
step "compatible with the last release"   python3 -I tools/apidiff.py versions/v1.0.0 src
step "cross-build aarch64-linux-musl"     zig build -Dtarget=aarch64-linux-musl --prefix out/cross/aarch64
step "cross-build x86_64-windows"         zig build -Dtarget=x86_64-windows --prefix out/cross/windows
exit $fail
