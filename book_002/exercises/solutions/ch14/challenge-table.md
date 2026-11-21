# Chapter 14, independent challenge: the interfaces of `unknown2`

Each row was checked by running `out/unknown2` under `strace` with the variations listed in the chapter; `check_ch14.py` repeats them.

| Interface | Evidence | Purpose | Confidence |
|---|---|---|---|
| environment variable `TOOL_CONF` | `ltrace`: `getenv("TOOL_CONF")`; the open of its value | names the configuration file | high |
| file `./tool.conf` (default, when `TOOL_CONF` is unset) | `strace`: `openat(AT_FDCWD, "./tool.conf", O_RDONLY)` | the configuration, read once, `key=value` lines | high |
| key `log=PATH` | `read` shows it; `openat(PATH, O_WRONLY\|O_CREAT\|O_APPEND)` follows | where the log is appended; **default `tool.log`** in the current directory when the key is absent | high |
| key `peer=PORT` | `read` shows it; `socket` and `connect` follow only when it is present and non-zero | the loopback port to contact; no key, no socket | high |
| TCP `127.0.0.1:PORT` | `strace`: `connect(..., sin_addr=inet_addr("127.0.0.1"))`; with a listener, `sendto` of **`ping\n`** (5 bytes) | contacts a peer and tells it "ping"; the result is logged (`peer answered` / `peer unreachable`) | high |
| the log file | `write` of `start on Linux\n` (the `sysname` from `uname`), then `peer answered\n` or `peer unreachable\n` | records that it ran and what the peer did | high |
| `uname` system call | `strace -e trace=uname` (or `ltrace`: `uname`) | puts the operating system's name in the log | high |
| `nanosleep` of 10 ms (`{tv_sec=0, tv_nsec=10000000}`) | `strace` | a short wait before it finishes; purpose unknown | medium: seen, but why is a guess |
| exit status **0** | `exited with 0` | normal end, also when the peer refuses | high |
| exit status **4** | no readable configuration file: message `no configuration` on standard error | cannot start | high |
| exit status **5** | the log cannot be opened (for example `log=/no/such/dir/x.log`) | cannot log | high |
| no other files, programs or network | the census shows only the above (plus the C library) | | medium: absence of evidence for the cases we tried |

What the table does not say: why the tool contacts a peer, or what the peer is. The source (`samples/unknown2.c`) confirms every row; the
two rows a first investigation usually misses are the **default log name** and **exit status 5**, because a first run is made with a
working log.
