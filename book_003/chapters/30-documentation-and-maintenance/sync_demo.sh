#!/bin/bash
# sync_demo.sh KIND - show tools/synccheck.py catching a documentation that drifted from the code, in a private copy:
#   key     the man page of the configuration file calls max_line_warn "max_warn"
#   exit    the man page says the tool exits with status 3 where the code says 2
#   version the man pages say 1.1.1 while the code and the changelog say 1.1.0
cd "$(dirname "$0")" || exit 2
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
ln -s "$PWD/src" "$d/src"; ln -s "$PWD/zig-out" "$d/zig-out"
cp -r man docs CHANGELOG.md "$d/"
case $1 in
  key)     sed -i 's/max_line_warn/max_warn/g' "$d/man/tally.conf.5" ;;
  exit)    sed -i 's/^\.B 2$/.B 3/' "$d/man/tally.1" ;;
  version) sed -i 's/"tally 1.1.0"/"tally 1.1.1"/' "$d/man/tally.1" "$d/man/tally.conf.5" ;;
  *) echo "usage: sync_demo.sh key|exit|version"; exit 2 ;;
esac
TALLY_ROOT=$d python3 -I tools/synccheck.py | grep FAIL
