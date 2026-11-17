# The running case study: curl 8.23.0

Book 2 investigates small programs the author wrote, so that every claim can be checked against the source. Real programs are different: they are large, they were written by many people, and nobody hands you the answer key. **curl** is the program the later chapters keep coming back to. It is not investigated as a whole (about 135,000 lines of C in the tarball's `lib/` and `src/`); each chapter picks one **bounded feature**, finds it in the binary, and checks the finding against the published source.

## Why curl

| What the book needs | curl |
|---|---|
| Small enough to investigate in stages | With the options used here, the binary is 780 KB stripped, and the features below are each a few functions |
| Packaged by distributions | In every major Linux distribution (and so on the reader's machine) |
| An official source repository and manual | <https://github.com/curl/curl>, <https://curl.se/docs/> and `man curl` |
| Meaningful system and library interactions | Sockets, `poll`, `getaddrinfo`, files, the terminal, signals |
| A second platform | Builds on Windows too (not used here: see below) |
| Reproducible | One tarball with a published checksum and signature ([PINNED.md](PINNED.md)) |

**What this curl is not.** It is built without TLS, compression, IPv6 or any protocol except `http` and `file` (the full list is in [PINNED.md](PINNED.md)), so that nothing but curl itself has to be pinned and the program that remains can be followed end to end. The cost is real: it cannot fetch `https://` URLs, and the Windows chapters of Book 2 will meet a Windows curl built differently. Where a chapter needs TLS, it says so and uses a different sample.

## Building it

```console
$ make            # fetch, verify the sha256, unpack, configure and build the three variants
$ make test       # check that each variant runs and that the facts below hold   (python3 -I check_case_study.py)
$ make test-ghidra  # also import two variants into Ghidra and check the function mapping (about two minutes)
$ make clean      # remove out/ (src/ stays); make distclean removes the tarball and the unpacked source too
```

Needs `gcc`, `make`, `curl` (to download), `sha256sum`, `strace`, `nm`, and for `test-ghidra` the Ghidra of Book 2's Appendix B. On the machine this was written on (12 cores, a busy desktop) a clean `make` takes about 50 seconds (46 s measured, all three variants, `JOBS=12`, with the machine otherwise idle; the same build took about 80 s for two variants earlier, with the machine busy).

| Variant | Flags | What it is for | `curl` size |
|---|---|---|---|
| `out/sym/src/curl` | `-O2 -g` | **The answer key.** Optimized as shipped, with symbols and DWARF: `nm`, `gdb` and Ghidra know the names | 4,150,576 bytes |
| `out/stripped/src/curl` | `-O2`, linked with `-s` | **What you meet in the field.** The same machine code at the same addresses, no names | 778,440 bytes |
| `out/o0/src/curl` | `-O0 -g` | The compiler's most literal translation, for reading the logic without optimization | 3,952,096 bytes |

The `sym` and `stripped` builds have exactly the same code (both 739,758 bytes of `.text`, `data`, `bss` as `size` counts them): stripping removes names, not code. Because the addresses agree, **`nm` on the `sym` build is the answer key for the `stripped` build**: the function at address A there is `FUN_A` in Ghidra here. `check_case_study.py --ghidra` checks that claim. (Ghidra adds `0x100000` to the addresses `nm` prints for a position-independent executable; the table below gives `nm`'s.)

## The source tree

```text
curl-8.23.0/
  src/        the command-line tool: 43 .c files, 33,604 lines.  tool_main.c, tool_operate.c, tool_getparam.c, tool_cb_*.c
  lib/        libcurl: 127 .c files, 101,237 lines.               easy.c, multi.c, transfer.c, http.c, urlapi.c, url.c, progress.c, ...
  include/    the public header curl/curl.h: the CURLcode error list and the option names
  docs/       the manual sources
```

`main` (in `src/tool_main.c`) calls `operate` (`src/tool_operate.c`), which parses the command line and then drives libcurl: `curl_easy_perform` for one transfer, which runs the *multi* interface's state machine in `lib/multi.c`. libcurl calls back into the tool to deliver data (`tool_write_cb`), ask for upload data (`tool_read_cb`) and draw the progress meter (`tool_progress_cb`).

## The plan: eight bounded features

Each row is one investigation. The functions are the ones the source defines; the sizes and addresses are those of the `sym` build as `nm -S` prints them. "In the stripped build" says what Ghidra's automatic analysis does with the function when there are no names.

| # | Feature | Source (curl 8.23.0) | `sym` address, size | In the stripped build |
|---|---|---|---|---|
| 1 | **Command-line parsing**: the option table and the parser | `src/tool_getparam.c`: `parse_args`, `getparameter`, the `aliases[]` table | `parse_args` `0x1de40`, 622 B; `getparameter` `0x19410`, 18,988 B | found as `FUN_` at the same addresses |
| 2 | **The HTTP request on the wire** | `lib/http.c`: `Curl_http` builds the request line and headers | `0x744d0`, 7,364 B | **not found** by auto-analysis: it is only reachable through the protocol handler table's `do_it` field (`lib/http.c`) |
| 3 | **The URL parser** | `lib/urlapi.c`: `curl_url_set` | `0x553e0`, 3,507 B | found |
| 4 | **The progress meter** | `src/tool_cb_prg.c`: `tool_progress_cb`, `progressbarinit`; `src/tool_progress.c`: `progress_meter` | `tool_progress_cb` `0x12600`, 1,964 B | `tool_progress_cb` **not found** (passed to libcurl as a pointer) |
| 5 | **The transfer callbacks**: data in, data out | `src/tool_cb_wrt.c`: `tool_write_cb`; `src/tool_cb_rea.c`: `tool_read_cb`; installed with `CURLOPT_WRITEFUNCTION` in `src/config2setopts.c` | `tool_write_cb` `0x13350`, 410 B; `tool_read_cb` `0x12e00`, 419 B | **not found**: their addresses are loaded and handed to `curl_easy_setopt`, never called directly |
| 6 | **The transfer state machine** | `lib/multi.c`: `multi_runsingle` (the `MSTATE_*` states), `curl_multi_perform`; `lib/easy.c`: `curl_easy_perform` | `multi_runsingle` `0x3a9d0`, 5,085 B | found |
| 7 | **Error codes and exit statuses** | `include/curl/curl.h` (`CURLcode`), `lib/strerror.c`: `curl_easy_strerror`; the tool returns the `CURLcode` as its exit status | `curl_easy_strerror` `0x4c3a0`, 736 B | found |
| 8 | **The `--version` feature list** | `src/tool_help.c`: `tool_version_info`; `lib/version.c`: `curl_version_info` | `tool_version_info` `0x1e5b0`, 678 B | found |

Also worth naming, because Chapter 7 starts from it: `main` (`0xdda0`, 260 B) is **not found** in the stripped build either (it is the argument `_start` hands to `__libc_start_main`; Book 2 Chapter 4 shows how to recognize it), and `operate` (`0x22550`, 2,453 B) is. At `-O2`, three functions the source defines are **inlined away and have no symbol at all**: `serial_transfers`, `single_transfer` and `easy_perform`. In the `-O0` build all three exist, together with `create_transfer`.

Auto-analysis of the stripped build finds 1,262 functions; the `sym` build has 1,669. The 407 it misses include every function in the table above that is marked "not found": those are the functions a reader has to find another way (cross-references to a string, the call to `curl_easy_setopt`, the table that holds the pointer), which is what the chapters on recovering functions teach.

## Facts every later chapter can rely on (all checked by `make test`)

```console
$ out/sym/src/curl --version
curl 8.23.0 (x86_64-pc-linux-gnu) libcurl/8.23.0
Release-Date: 2026-10-14
Protocols: file http ipfs ipns
Features: Largefile threadsafe
```

- A fetch of `http://127.0.0.1:PORT/hello.txt` from a local `python3 -m http.server` is one `socket`, one `connect` (non-blocking: `EINPROGRESS`), two `poll`s, one `sendto` whose text begins `GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1:PORT\r\n`, a `recvfrom` that first returns `EAGAIN` and then the response (`HTTP/1.0 200 OK ...`), a `recvfrom` that returns 0, `close`, and one `write(1, ..., N)`.
- Exit statuses: `0` for a transfer that worked (**including an HTTP 404 page**, unless `-f` is given); `7` for a closed port (`CURLE_COULDNT_CONNECT`); `22` for `-f` with an HTTP error status (`CURLE_HTTP_RETURNED_ERROR`); `2` for an unknown option (the message is `curl: option --nope: is unknown`).
- When the body goes to a file (`-o FILE`) and `-s` is not given, a progress meter header (`% Total    % Received % Xferd  Average Speed ...`) is printed on standard error.
- Network capture: `tcpdump` and `tshark` need `CAP_NET_RAW`, which an ordinary user on this machine does not have (`tcpdump: lo: You don't have permission to perform this capture on that device`). The chapters therefore see the request through `strace -e sendto` or a small Python recording proxy, and treat `tshark` on saved capture files.
- `ltrace` works on this build because it links the C library dynamically: `ltrace -e setsockopt` lists the five `setsockopt` calls on the transfer's socket.

## What is not here

- No TLS: no `https://`. A Windows build of curl: not built (no Windows toolchain on the author's machine); the Windows chapters will use another sample or document that gap.
- The build is `x86-64` only, gcc 15.2.0 only. A different compiler gives different code and different addresses; the tables above are for this build. `check_case_study.py` pins the properties (which function exists, which is inlined) and the facts, not the addresses.
