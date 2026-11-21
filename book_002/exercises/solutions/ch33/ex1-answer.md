# Exercise 1: the exit statuses (spoilers)

Commands (run in `out/`, `echo $?` after each; the checker `check_ch33.py` re-runs all of them):

| Status | Situation | Command | Evidence |
|---:|---|---|---|
| 0 | normal run | `echo 1 \| ./histo` | prints one bucket [C14] |
| 1 | invalid option | `./histo -z` | `invalid option -- 'z'`, then the help on standard error [C14] |
| 1 | width not positive, from the configuration file | `printf 'width=-5\n' > x.conf; echo 7 \| ./histo -c x.conf` | `histo: width must be positive` [C13] |
| 2 | no numbers | `./histo data/empty.txt` | `histo: no data` [C14] |
| 2 | too many bad lines | `./histo data/mostly-bad.txt` | `histo: too many bad lines (3 of 5)` and the histogram [C15] |
| 2 | strict mode | `HISTO_STRICT=1 ./histo data/edges.txt` | stops at the first bad line [C18] |
| 3 | missing input | `./histo /nonexistent` | `No such file or directory` [C14] |
| 3 | missing configuration | `./histo -c /nonexistent` | `cannot read config` [C14] |
| 4 | `calloc` or `realloc` fails | cannot be provoked by input of normal size | in the code: `perror` then `mov edi,4; call exit` at the `.cold` parts of `add_value` and `print_histogram` [C14] |

The nightly job can cause status 2 with a few bad lines: the rule is `bad * 100 > max_bad * lines`; `max_bad` is 10 unless the configuration file says otherwise, so 2 bad lines in 10 fail and 1 in 10 passes [C15]. It comes from the global `cfg` (default 10, key `max_bad`) read by `load_config`.
