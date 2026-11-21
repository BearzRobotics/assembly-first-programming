# Documentation exercise: getopt(3) (spoilers)

The Linux man-pages page `getopt(3)` says: long option names may be abbreviated if the abbreviation is unique or is an exact match for some defined option; and that `--` terminates option scanning (the element after it is a non-option argument even if it starts with `-`).

Experiments on `out/histo`, all in [C23]: `--cs` works as `--csv`; `--c` also works (`-c` is a *short* option and does not count: among the long options only `csv` starts with `c`); `--h` is `--help`; `--a` is the undocumented `--audit`, so an abbreviation can reach an option that `--help` never lists. A file called `-s` is read with `./histo -- -s` (without `--` the program takes `-s` as the statistics option and reads standard input instead).
