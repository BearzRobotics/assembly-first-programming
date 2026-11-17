# Helpers for the chapter's demo scripts (sourced). Servers are started in the background, we wait for their
# "listening" line, and everything is stopped and removed when the script ends.
B=./zig-out/bin
T=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$T"' EXIT

# start OUTFILE COMMAND...   run COMMAND in the background and wait (at most 10 s) until it prints "listening"
start() {
  local out=$1; shift
  "$@" >"$out" 2>&1 &
  for _ in $(seq 500); do grep -q listening "$out" && return 0; sleep 0.02; done
  echo "server did not start: $*" >&2; return 1
}
