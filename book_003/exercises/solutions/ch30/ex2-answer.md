# Exercise 2: reading `apidiff.py`

`python3 -I tools/apidiff.py src versions/v1.1.1-bad` (a "patch release" built from 1.1.0):

* `CHANGED zig fn add`: the parameters swapped places (`(total: *Counts, part: Counts)` became `(part: Counts, total: *Counts)`). Every Zig
  caller that wrote `add(&t, p)` no longer compiles: a source-incompatible change, so a **major** release.
* `REMOVED symbol tally_count_ex`: a C program linked against 1.1.0 that calls it now fails to start (`symbol lookup error`): ABI break,
  **major**.
* Needed bump major, bump made patch: `VERSION TOO LOW`, exit status 1.

`python3 -I tools/apidiff.py versions/v1.0.0 versions/v1.1.0-wrong` (the tempting 1.1.0 in which `TallyCounts` itself grew a field):

* `CHANGED c-struct TallyCounts: lines:u64,words:u64,bytes:u64 -> lines:u64,words:u64,bytes:u64,max_line:u64`. No symbol was removed and
  the Zig API only gained things, so a test of the *symbols* alone would call this release compatible. It is not: `abi_demo.sh wrong`
  shows an old caller's canary overwritten. Needed major, bump made minor: `VERSION TOO LOW`.

The lesson: each of the three views catches something the other two miss.
