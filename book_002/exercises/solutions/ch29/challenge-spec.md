# Behavioural specification: `curl -C N` (continue at offset) for `file://` URLs

**Version 1.** Subject: curl 8.23.0 (the pinned case-study build), run as `curl -s -S [ARGS...] file:///PATH`. Terms: **N** is the argument of `-C`; **size** is the length of the file. Evidence: `challenge-cases.jsonl` (recorded by `check_ch29.py`'s helper), `challenge-model.py`.

| id | status | rule |
|---|---|---|
| D1 | OBSERVED | If N is an unsigned decimal number (ASCII digits only, at least one; leading zeros allowed, so `007` is 7) not above 9223372036854775807, standard output is the bytes of the file from offset N to the end, and the exit status is 0, as for `-r N-`. |
| D2 | OBSERVED | N equal to size gives empty output and status 0. N above size gives empty output, status 36 and `curl: (36) failed to resume file:// transfer` (the same message as `-r A-` with A above size). |
| D3 | OBSERVED | Any other N (empty, negative, with a sign, a space, a letter, `0x5`, `1e1`, a number above 9223372036854775807 or with 20 digits, `5-9`) is refused before any transfer: status 2, standard error `curl: option -C: expected a proper numerical parameter` (the option named as typed) and `curl: try 'curl --help' for more information`. |
| D4 | OBSERVED | The special value `-` ("continue automatically") with no output file writes the whole file and exits 0 (it behaves as offset 0). |
| D5 | OBSERVED | If `-C` is given twice, the last one is used. |
| D6 | OBSERVED | `-C` and `-r`/`--range` together are refused. The command line is read from left to right and the **first option that completes the conflict** (the second kind to appear) is the one refused, **before its argument is looked at**: status 2, standard error `curl: --continue-at is mutually exclusive with --range`, then `curl: option NAME: is badly used here` with NAME as typed for that option (`-C`, `-r` or `--range`), then `curl: try 'curl --help' for more information`. An earlier invalid argument (an empty `-r` argument, a bad `-C` number) is reported first, with its own message. |
| D7 | OBSERVED | An empty file with `-C 0` gives empty output and status 0; with `-C 5` it is status 36 as in D2. |
| D8 | UNSPECIFIED | `-C` with an output file (`-o`), with `http://` URLs, and `-C -` with an existing output file. |

## Differences from `-r N-` that an implementer who knew only `-r` would get wrong

1. **Validation.** `-r` accepts any text on `file://` and turns malformed ranges into status 33; `-C` validates the number first (status 2, a message about `-C`).
2. **Rewriting.** `-r 5abc` means `5-`; `-C 5abc` is an error. `-r 007` and `-C 007` agree.
3. **Overflow.** Numbers above 2^63 - 1 are an error for `-C` (D3) and are unspecified for `-r`.
4. **Messages.** A start past the end gives the *same* message for both (`failed to resume file:// transfer`); but `-r` has the other status-36 message for suffixes and `-C` has no suffix form.
5. **Both together** is an error (D6), whereas two `-r` options are fine (R6).
