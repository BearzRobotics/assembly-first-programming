#!/bin/sh
# safe-run.sh PROGRAM [ARGS...] - run a program you do not trust a little less dangerously (section 27.1). It
#   * prints the program's SHA-256 first (so your notes say exactly which file you ran),
#   * gives it no network: a new network namespace with only a loopback interface that is down (unshare --net, which needs --map-root-user to work without root),
#   * limits it to 10 seconds of wall-clock time and 1 GiB of memory.
# It does NOT hide your files, and a program that exploits the kernel is not stopped by it. Use a virtual machine for anything you really distrust.
set -e
[ $# -ge 1 ] || { echo "usage: safe-run.sh PROGRAM [ARGS...]" >&2; exit 2; }
echo "sha256 $(sha256sum "$1" | cut -d' ' -f1)  $1"
exec unshare --net --map-root-user timeout 10 prlimit --as=1073741824 -- "$@"
