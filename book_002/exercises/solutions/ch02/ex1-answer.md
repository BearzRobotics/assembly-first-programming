# Chapter 2, exercise 1: check your workbench

On the author's machine `./check_workbench.sh` prints `ok` for every required tool and exits 0. With `ltrace` hidden from the `PATH` (a temporary directory of symbolic links to everything in `/usr/bin` except `ltrace`, used as the whole `PATH` for one command) it prints

```text
  MISSING  ltrace     (required)
```

and exits **1** (the status that says "a required tool is missing"). Optional tools never change the status. `check_ch02.py` re-does this test.
