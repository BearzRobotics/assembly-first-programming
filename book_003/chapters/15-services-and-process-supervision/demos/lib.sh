# Helpers for the chapter's demo scripts (sourced). A private temp directory, a supervisor started in the background with
# its log in $T/log, and `ctl` to talk to it. Everything is stopped and removed at the end.
B=$PWD/zig-out/bin
T=$(mktemp -d)
SUP_PID=
trap 'ctl shutdown >/dev/null 2>&1; [ -n "$SUP_PID" ] && timeout 5 tail --pid=$SUP_PID -f /dev/null; kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT

ctl() { timeout 10 $B/zsupctl --socket $T/ctl "$@"; }

# supervise [zsup options...]  starts zsup on $T/conf and waits until its socket exists
supervise() {
  $B/zsup "$@" --log $T/log --socket $T/ctl $T/conf &
  SUP_PID=$!
  for _ in $(seq 500); do [ -S $T/ctl ] && return 0; sleep 0.02; done
  echo "zsup did not start" >&2; return 1
}

# the log lines of one service, in order
svclog() { grep -E "^(\[$1\]|zsup: $1:)" $T/log; }
