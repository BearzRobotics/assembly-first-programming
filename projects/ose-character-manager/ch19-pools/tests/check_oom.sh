#!/bin/bash
# The out-of-memory paths: run one busy session (40 adds, 20 removals, 10 undos, listings) under a limit on the
# address space (ulimit -v, in KiB) and sweep the limit through the narrow band where the program's own mmap calls
# start to fail (about 286 to 298 KiB on the machine this was written on; below about 150 the kernel cannot start the program, above
# the band nothing fails, so the sweep is wide and does not depend on the exact numbers).
# Pass: at every limit the program exits 0 or 1 (never a signal), and every exit 0 ends with "Goodbye." The sweep
# must also have reached the paths: some limit must make an add (or a remove) refuse with "Out of memory".
cd "$(dirname "$0")/.." || exit 2
session=$(mktemp)
python3 -I - > "$session" <<'PY'
print("5\n3")
for i in range(40): print(f"7\nHero{i:02d}")
for i in range(0, 40, 2): print(f"r\nHero{i:02d}")
for i in range(10): print("u")
print("g\n8\nk\nq")
PY
bad=0; refused=0; finished=0
for kb in $(seq 150 2 420); do
  out=$(bash -c "ulimit -v $kb; exec ./character" < "$session" 2>&1); rc=$?
  if [ $rc -gt 1 ] && [ -z "$out" ]; then continue; fi   # the kernel could not even start it: not the program's doing
  if [ $rc -gt 1 ]; then echo "FAIL  limit $kb KiB: exit status $rc (a crash)"; bad=1; fi
  if [ $rc -eq 0 ]; then
    finished=$((finished+1))
    echo "$out" | tail -1 | grep -q 'Goodbye\.' || { echo "FAIL  limit $kb KiB: exit 0 without Goodbye."; bad=1; }
    echo "$out" | grep -q 'Out of memory' && refused=$((refused+1))
  fi
done
rm -f "$session"
[ $refused -gt 0 ] || { echo "FAIL  no limit in the sweep made the program refuse for lack of memory (the sweep missed the band)"; bad=1; }
[ $bad -eq 0 ] && echo "pass  out of memory: $refused of $finished limits made a command refuse and the program carried on; none crashed"
exit $bad
