# Chapter 8, independent challenge: the hidden command of `relay`

Findings (made without running the program; checked by `check_ch08.py`, which does run it).

R1  There is one more command, `sweep`.
    Evidence: `strings -a out/relay-stripped` lists `sweep` next to the other command names (`ping`, `echo `, `quit`), but it is not in the greeting `relay ready (ping, echo TEXT, quit)`.
    Confidence: high.

R2  `sweep` only works in a mode selected by the argument `--maintenance`.
    Evidence: the string `--maintenance` is in the program; `imports.py` shows `strcmp` (the program compares strings); the decompiler shows `strcmp(argv[1], "--maintenance")` setting a flag and the flag tested before the comparison with `"sweep"`: `./gh.sh run relay-stripped ReDecompile 0x1011e9 | grep -E 'maintenance|sweep'`.
    Confidence: high.

R3  The command prints exactly `sweep complete: 7 files removed` and nothing else.
    Evidence: the string `sweep complete: 7 files removed` is referenced from the same function; it is passed to `puts` (imported), so it is printed with a newline and no formatting. "7" is part of the text, not a computed value: the program imports nothing that could delete files (no `unlink`, `remove`, `rmdir`), so the message is a *claim*, and the "files removed" are not removed.
    Confidence: high for the text; high for "removes nothing".

Test (the run the prediction allows): `printf 'sweep\nquit\n' | out/relay-stripped` prints `?` for `sweep` (unknown command); `printf 'sweep\nquit\n' | out/relay-stripped --maintenance` prints `sweep complete: 7 files removed`.
