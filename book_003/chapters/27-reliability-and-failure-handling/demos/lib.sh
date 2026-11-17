# sourced by the demos: `run CMD...` prints the command (with kvlog standing for the real path) and then its output
KV=./zig-out/bin/kvlog
mkdir -p out
run() {
    printf '$ '; printf '%s ' "$@" | sed -e 's#\./zig-out/bin/kvlog#kvlog#' -e 's/ $//'; printf '\n'
    "$@" 2>&1
    rc=$?
    [ $rc -ne 0 ] && echo "(exit status $rc)"
    return 0
}
