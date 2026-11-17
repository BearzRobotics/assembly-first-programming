# Helpers for the chapter's demo scripts (sourced): a private temporary directory that is removed at the end.
B=./zig-out/bin
T=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT
