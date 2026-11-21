# tabfmt: deviations and replicated quirks

One entry per decision. Format: what the reference does, the evidence (a case or a command), the decision, the reason, the risk, the test.

## D1: `-w` with a value that is not a plain integer (deviation)

- **Reference:** reads the value with C `atoi`: `-w abc` is 0 (no limit), `-w 3x` is 3, `-w " 3"` is 3. No error.
- **Evidence:** cases `w-junk`, `w-trailing`, `w-space`.
- **Decision:** deviate. `tabfmt.py` rejects anything that is not an optional sign and digits: status 2, message `tabfmt: bad width`.
- **Reason:** a typo such as `-w 3x` silently doing something else hides the mistake; the specification (R13) records the reference's behaviour so that the choice is visible.
- **Risk:** a script that relied on `-w abc` meaning "no limit" fails with status 2 instead of working.
- **Test:** `deviations.json` (D1): the three cases expect status 2; `difftest.py` reports the tag `wbad` as a known deviation, not as a failure.

## D2: a NUL byte ends the line (replicated)

- **Reference:** everything from the first NUL byte of a line to its end is ignored (R9). A line that starts with NUL is a blank line.
- **Evidence:** cases `nul-mid`, `nul-first`. The line length limit (R7) is checked before this, on all the bytes.
- **Decision:** replicate. **Reason:** output compatibility is the goal of this implementation, and the behaviour is deterministic. **Risk:** data after a NUL is lost silently, as it is in the reference.

## D3: widths are counted in bytes (replicated)

- **Reference:** `é` counts 2, so tables with UTF-8 text are misaligned on screen (R12).
- **Evidence:** case `utf8-width`. **Decision:** replicate. **Risk:** looks like a bug to users; documented so nobody "fixes" it by accident.

## D4: the limit is 4095 bytes, not 4096 (replicated)

- **Reference:** a line of 4096 bytes is rejected (R7); the first draft of the specification said "longer than 4096".
- **Evidence:** cases `limit-4095`, `limit-4096`, `limit-cr`, `limit-nul`. **Decision:** replicate. **Risk:** none known.

## D5: `POSIXLY_CORRECT` (not replicated, not specified)

- **Reference:** the C library's `getopt` stops permuting arguments when this variable is set. `tabfmt.py` ignores the variable. R1 says "not specified".
- **Evidence:** none: the test harness runs both programs without the variable. **Decision:** leave open. **Risk:** an unusual environment gives different results.
