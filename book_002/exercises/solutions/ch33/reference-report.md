# Investigation report: `histo` (Chapter 33, reference answer)

**SPOILERS: the complete answer to Project 1.** Written the way the project asks: every statement carries a tag `[Cnn]`; `check_ch33.py` re-runs the test behind each tag against the sample (`make test` in the chapter directory). Tools: binutils 2.46 (`readelf`, `nm`, `objdump`), GCC 15.2.0 build of the sample, Ghidra 12.2 headless, `strace`. Sample: `out/histo` (sha256 recorded in the evidence log; the build is reproducible with the chapter's Makefile).

## 1. Summary

`histo` is a 64-bit PIE command-line program written in C, compiled by GCC 15.2.0 for Ubuntu, linked against libc and libm [C01, C02, C03]. It reads numbers (one per line) from files or standard input, sorts them, groups them into buckets of a configurable width and prints a text histogram, or CSV, optionally with summary statistics [C20, C21, C22]. It reads a small configuration file from one of four places [C10]. It talks to no network, starts no process and writes no file unless asked to with an option that its help text does not mention [C05, C24, C19].

The nightly job's exit status 2 has three causes [C14]: no numbers at all, more than 10 percent of the input lines being unparsable (the threshold can be changed in the configuration file), or, when `HISTO_STRICT` is set in the environment, any unparsable line [C15, C18]. Lines that "look like numbers" but are not (`nan`, `inf`, `12abc`, a number followed by a comment) count as bad; hexadecimal (`0x10`) and exponent notation (`1e3`) are accepted [C16]. A line longer than 127 characters is silently read as several pieces [C17]. A configuration file written as `width = 25` (spaces around the equals sign) does not set the width: the key is read as `width ` and skipped with a warning [C12].

Not established: who wrote it, and whether `HISTO_CONF`, `--audit` and `HISTO_STRICT` are used by the nightly job (the job's environment was not available).

## 2. Scope and method

Questions asked: what it does, what it depends on, what it reads besides its input, why it exits with 2. Method: identification with `file` and `readelf`, dependencies with `readelf -d` and `nm -D`, Ghidra headless for functions and strings, the start-up code for `main`, then runs with `strace` and with hand-made inputs (the chapter's `out/data` and small ones typed on standard input), recording the exit status of every run. Not done: no source was read, nothing was run as another user, the program was not modified, and no debugger was needed (the decompiler and the runs were enough).

## 3. Identification

An ELF 64-bit little-endian executable for x86-64, type DYN with the PIE flag, interpreter `/lib64/ld-linux-x86-64.so.2`, no symbol table (stripped) [C01]. The `.comment` section says `GCC: (Ubuntu 15.2.0-16ubuntu1) 15.2.0` [C02]. A stripped build with the same flags has identical code at identical addresses, so symbols recovered by naming functions in Ghidra apply to the shipped file [C09].

## 4. Dependencies

Needed libraries, in order: `libm.so.6`, `libc.so.6` [C03]. 29 imported functions [C04], which fall into groups [C05]:

| Purpose | Imports |
|---|---|
| files | `fopen`, `fclose`, `fgets`, `fwrite`, `access`, `perror`, `strerror` |
| environment and options | `getenv`, `getopt_long` |
| text and numbers | `strtod`, `strtol` (as `__isoc23_strtol`), `strchr`, `strcmp`, `strlen`, `__ctype_b_loc` (the `isspace` table) |
| memory | `calloc`, `realloc`, `free` |
| sorting and math | `qsort`, `floor`, `sqrt` |
| output | `__printf_chk`, `__fprintf_chk`, `putc`, `fwrite` |
| process | `exit`, `__libc_start_main`, `__stack_chk_fail` |

Absent, and so not possible without a trick: sockets, `fork`/`exec`/`system`/`popen`, `unlink`/`rename`/`mkdir`, `signal`, `dlopen`, `setenv`, `malloc` (it uses `calloc` and `realloc`) [C05]. A run under `strace` shows no network or process call, and no file opened for writing, except with `--audit` [C24].

## 5. Architecture

Ghidra finds seven of the program's functions and names them `FUN_...`; it does **not** find `main` (it is only referenced from the start-up code, as an argument of `__libc_start_main`) nor the sort comparison function (it is only passed to `qsort` as a pointer) [C06]. `main` is recovered from the instruction before the call to `__libc_start_main` [C07]. The program's nine functions (addresses are file offsets; add 0x100000 for Ghidra's):

| Address | Size | Name | Job |
|---|---:|---|---|
| 0x13f0 | 1067 | `main` | options with `getopt_long`, the configuration, the input files in order, then the output and the exit status |
| 0x1970 | 157 | `add_value` | append a number to a growing array (`realloc`, doubling from 256 entries); exits 4 if it fails |
| 0x1940 | 33 | `cmp_double` | comparison function of `qsort` |
| 0x1a10 | 497 | `print_histogram` | sort, build buckets, print bars or CSV; exits 4 if `calloc` fails |
| 0x1c10 | 265 | `print_stats` | one line: n, min, max, mean, standard deviation |
| 0x1d20 | 25 | `usage` | print the help text |
| 0x1d40 | 678 | `load_config` | read a `key=value` file |
| 0x1ff0 | 440 | `read_stream` | read lines, parse numbers, count bad lines |
| 0x21b0 | 167 | `find_config` | decide which configuration file to read |

```text
                    +-----------------------------------------+
                    |                  main                   |
                    +-+-------+-------+-------+-------+------+-+
                      |       |       |       |       |      |
                      v       v       v       v       v      v
                  usage  find_config load_config read_stream print_histogram print_stats
                                                    |            |
                                                    v            v (as a pointer)
                                                add_value     cmp_double  --> qsort
```

The call graph is exactly this: no other function of the program calls another [C08]. The state is a handful of globals: the configuration (width, longest bar, bad-line percentage, fill character), the value array and its count and capacity, and two counters (lines read, bad lines).

## 6. Behaviour

**Input.** Standard input when no file is named, `-` means standard input, several files are concatenated; a missing file stops the run with status 3 before any output [C22]. Blank lines and lines starting with `#` are ignored and not counted; every other line must be exactly one number [C16]. Buffer: 128 bytes per `fgets`, so a longer line is read as several pieces [C17].

**Buckets.** `[lo,hi)` with `lo = floor(v / width) * width`: 10 is in `[10,20)`, negative values go downwards, only buckets with at least one value are printed. A bar has `ceil(count * longest_bar / largest_count)` characters, so the largest bucket always gets the full length and no non-empty bucket gets an empty bar [C20]. `-s` adds `n=… min=… max=… mean=… sd=…` (population standard deviation, three decimals) [C21].

**Options.** `-w WIDTH`, `-m BARLEN`, `-s`, `-q`, `--csv`, `-c FILE`, `--help`, and the undocumented `--audit`. `getopt_long` accepts every unambiguous abbreviation of a long option (`--cs`, `--a`, `--h`; `--c` means `--csv`), and `--` ends the options [C23]. The command line overrides the file; a width or bar length of 0 on the command line is ignored, not an error [C13].

**Configuration.** Searched in this order, the first that exists being the only one read: the `-c` argument, `$HISTO_CONF`, `./histo.conf`, `~/.histo.conf` [C10]. Keys: `width`, `max_bar`, `max_bad`, `fill`; an unknown key or a line without `=` gives a warning and is skipped; comments and blank lines are ignored [C11]. Spaces before the key or after the value are trimmed; spaces *between key and `=`* are not [C12]. A configuration width that is zero or negative is an error, exit status 1 [C13].

**Exit statuses.** 0 success; 1 an invalid option or a non-positive width; 2 no data, too many bad lines, or strict mode; 3 an input or configuration file that cannot be opened; 4 only if `calloc` or `realloc` fails (the code is in the cold paths of `add_value` and `print_histogram`: `perror`, then `exit(4)`) [C14]. The bad-line rule is `bad * 100 > max_bad * lines` with `max_bad` 10 by default; the histogram is printed before the program exits with 2 [C15].

## 7. Undocumented behaviour and quirks

1. `HISTO_STRICT` (any value, even empty): stop at the first bad line, status 2, no output [C18].
2. `HISTO_CONF`: the configuration file, before the working directory and the home directory [C10].
3. `--audit`: writes `histo.audit` (`lines=… bad=… values=…`) in the current directory, before the no-data and bad-line exits; nothing is written when the run stops for strictness or a missing file [C19].
4. Hexadecimal and exponent notation are numbers; `nan` and `inf` are bad lines [C16]. `-0` is printed with its sign: `-0,10` [C20].
5. A configuration file with spaces around `=` is silently half ignored [C12].
6. The 127-character line limit [C17].

## 8. Limits and open questions

The environment of the nightly job is unknown, so the most likely cause of its failures (a data file with more than 10 percent of bad lines, for example a header line plus a few text lines in a short file) is a hypothesis; the program's own warnings go to standard error, which the job may discard. Locale: all runs used `LC_ALL=C`; `strtod` follows the locale's decimal separator, which was not tested. Behaviour for very large inputs (memory, time) was not measured. The compiler's choices (the `.cold` split, `strtol` for `atoi`) are specific to this build.

## 9. The other build (`histo2`)

Two differences from `histo`: its buckets are `(lo,hi]` although it prints `[lo,hi)` (the value 10 is counted in `[0,10)`, the value 0 in `[-10,0)`), and it looks for `~/.histo.conf` **before** `./histo.conf` [C25]. A function-by-function comparison of the disassembly (addresses and call targets removed) shows exactly two functions that differ: `find_config` and `print_histogram` [C26].

## 10. Evidence index

Each tag `[Cnn]` is backed by the check of the same number in `check_ch33.py`, which prints the claim and `pass`. The checks use fresh temporary directories and a clean environment (`LC_ALL=C`, an empty `HOME`) so that the results do not depend on the machine.
