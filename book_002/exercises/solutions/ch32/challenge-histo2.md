# Independent challenge: histo2 (spoilers)

There are two behavioural differences [C25]:

1. **Bucket boundaries.** `printf '0\n10\n20\n' | ./histo --csv` gives `0,10,1 / 10,20,1 / 20,30,1`; `histo2` gives `-10,0,1 / 0,10,1 / 10,20,1`: its buckets contain the upper edge, `(lo,hi]`, although the labels still say `[lo,hi)`. In the code: `print_histogram` uses `ceil(v / width) - 1` instead of `floor(v / width)`.
2. **Configuration order.** With `~/.histo.conf` (`width=5`) and `./histo.conf` (`width=50`) both present, `histo` uses the working directory's file and `histo2` the home directory's. In the code: the two `access` checks in `find_config` are swapped.

Method used: a function-by-function comparison of the two disassemblies with addresses and call targets removed (`objdump -d` for each, split by symbol ranges of the answer keys, which a reader without them gets from Ghidra's function list at the same addresses of the stripped files): exactly `find_config` and `print_histogram` differ [C26]; the behavioural differences were then found by differential runs of both programs on the same inputs. Everything else behaves identically on the chapter's inputs.
