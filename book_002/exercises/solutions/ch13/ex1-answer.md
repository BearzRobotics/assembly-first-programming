# Chapter 13, exercise 1: the configuration file's format

```console
$ printf 'log=out/demo/only-log.txt\n' > out/demo/only-log.conf
$ TOOL_CONF=out/demo/only-log.conf strace -f -o out/demo/ex1.trace ./out/unknown2
```

The system call that shows the format is **`read`** on the configuration file's descriptor:
`read(3, "log=out/demo/only-log.txt\n", 4096) = 26`. The file is plain text, one `key=value` pair per line (the program asks the C
library for lines: `ltrace` shows `fgets`).

With no `peer=` line the program makes **no `socket` and no `connect` call** at all: the `connect` in the earlier trace was the
consequence of the key, not something the program always does. (Evidence: `check_ch13.py`, exercise 1.)
