# Chapter 11, exercise 4 - decode the chain

The call site in `multi_runsingle` (`0x3b0b0`..`0x3b0d6`) loads, starting from `rbx` = the transfer (the first argument of the function it sits in):

| load | offset | the field (from `gdb`'s `ptype /o` on the symbol build) | the structure it belongs to |
|---|---|---|---|
| `[rbx + 0x10]` | 16 | `struct connectdata *conn` | `struct Curl_easy` (the transfer) |
| `[rax + 0x40]` | 64 | `const struct Curl_scheme *scheme` | `struct connectdata` (the connection) |
| `[rax + 0x8]`  | 8  | `const struct Curl_protocol *run` | `struct Curl_scheme` (40 bytes) |
| `[rax + 0x8]`  | 8  | `CURLcode (*do_it)(struct Curl_easy *, bool *)` | `struct Curl_protocol` (17 slots, 136 bytes) |

```console
$ gdb -batch -ex 'ptype /o struct Curl_easy' case-study/out/sym/src/curl | grep ' conn;'
/*     16      |       8 */    struct connectdata *conn;
$ gdb -batch -ex 'ptype /o struct connectdata' case-study/out/sym/src/curl | grep ' scheme;'
/*     64      |       8 */    const struct Curl_scheme *scheme;
```

So the call is `data->conn->scheme->run->do_it(data, &done)`. A chain of loads, each from the pointer the last one produced, **is** a path through nested structures; the offsets alone fix the layout of the first fields of four structures. `check_ch11.py` runs the two `gdb` commands and checks the four offsets.
