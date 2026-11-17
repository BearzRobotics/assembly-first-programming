# Chapter 27, documentation exercise: sha256sum --check

From the GNU coreutils manual (section "sha2 utilities") and `man sha256sum`; verified with coreutils 9.7 on a scratch directory with files `a` and `b`
and a list `sums` made by `sha256sum a b > sums`.

1. `--check` reads the lines of the list file (`HASH  NAME`), hashes the named files and prints `NAME: OK` or `NAME: FAILED` for each; at the end a changed file
   gives `sha256sum: WARNING: 1 computed checksum did NOT match`. The exit status of the whole command is **1** if any file failed (or could not be read), **0** if all are OK.
2. `--ignore-missing` says that a listed file that does not exist is not a failure and prints nothing for it (with `b` renamed away and `a` unchanged: `a: OK`, status 0;
   without the option: `sha256sum: b: No such file or directory`, `b: FAILED open or read`, status 1). `--status` suppresses the normal output: nothing is printed for OK or
   FAILED lines and only the exit status tells the outcome (error messages about unreadable files are still printed).
3. All verified by `check_ch27.py`. `provlog.py verify` mimics `--check` *without* `--ignore-missing`: one line per record (`OK`, `CHANGED` or `MISSING`) and exit status 1 if any is not OK.
   It differs in that its list is a log of records (a file may appear several times, each time with the hash it had then).
