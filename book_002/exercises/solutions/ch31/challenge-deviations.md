# deviations.md for challenge-tabfmt.c

The C implementation follows specification version 2, including its choices:

- **D1 (deviation):** `-w` with a value that is not an optional sign followed by digits is `tabfmt: bad width`, status 2 (the original reads it with `atoi`). The C program checks the digits itself and uses `strtol` for the number.
- **R5:** a directory is opened with `open(2)` and read with `read(2)`; the read fails with `EISDIR`, which the program treats as end of input, so the output is empty and the status 0, as the original does.
- **Not honoured:** `POSIXLY_CORRECT` (R1 leaves it unspecified).
- **Values above 2147483647 in `-w`:** `strtol` gives a `long`, so they are accepted as huge widths (no cut); the original's `int` conversion gives other results (exercise 4's D6 would reject them).
