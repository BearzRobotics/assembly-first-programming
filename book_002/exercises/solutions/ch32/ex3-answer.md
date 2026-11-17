# Exercise 3: what the help does not say (spoilers)

How to find them from the binary alone: `strings` and Ghidra's string list show `HISTO_CONF`, `HISTO_STRICT`, `histo.audit` and `--audit`-like text; `nm -D` shows `getenv`; the decompilation of `main` shows the `getopt_long` option table with three entries (`csv`, `help`, `audit`) of which the help text mentions two.

- `--audit` (and any abbreviation: `--a`): writes `histo.audit` with `lines=… bad=… values=…` in the current directory [C19].
- `HISTO_STRICT` in the environment, whatever its value: the first bad line ends the run with status 2 and no histogram [C18].
- `HISTO_CONF`: the configuration file to use, after `-c` and before `./histo.conf` [C10].

Each was shown by a run: `echo 5 | ./histo --a; cat histo.audit` prints `lines=1 bad=0 values=1`; `printf '1\nx\n' | HISTO_STRICT= ./histo` prints the strict-mode message and exits 2.
