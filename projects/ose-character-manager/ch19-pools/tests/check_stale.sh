#!/bin/sh
# The control for the graveyard: character_stalebug frees each graveyard slot too early (the handle stays on the undo stack).
# The program must NOTICE: g reports the lost entry, and u refuses to restore anything.
cd "$(dirname "$0")/.." || exit 2
out=$(printf 'r\nPip Underbough\ng\nu\n8\nq\n' | ./character_stalebug | sed 's/^> //')
echo "$out" | grep -q '^1\. (lost: stale graveyard handle)$' || { echo "FAIL  the stale handle was not reported by g"; exit 1; }
echo "$out" | grep -q 'Internal error: the graveyard entry is gone (stale handle). Nothing restored.' || { echo "FAIL  u did not refuse"; exit 1; }
if echo "$out" | grep -q '^[0-9]\. Pip Underbough'; then echo "FAIL  the stale build restored a character"; exit 1; fi
echo "pass  a premature free is caught: g says the entry is lost and u refuses (stale handle)"
