# Chapter 7, exercise 4: the callees of `main`

`./gh.sh run curl-stripped ReDefineFunction 0x10dda0 main` and then `./gh.sh run curl-stripped ReCallGraph 0x10dda0 1` give five functions of `main`'s own and three library calls (`fcntl`, `signal`, `open`: the descriptor check and `signal(SIGPIPE, SIG_IGN)`, which the source confirms in `tool_main.c`). With the answer key (`python3 -I keymap.py ADDRESS...`):

| Ghidra address | Size | Name in the answer key | What it is for |
|---|---|---|---|
| `0x113e30` | 196 | `globalconf_init` | set up the tool's global configuration (called first) |
| `0x113f00` | 243 | `globalconf_free` | release it at the end |
| `0x11f7e0` | 226 | `errorf` | report an error to the user |
| `0x122550` | 2,357 | `operate` | run the whole operation: parse the command line, set up and perform the transfers |
| `0x1273d0` | 19 | `tool_init_stderr` | set up the stream errors are written to |

The sizes are the numbers Ghidra prints (addresses in the function body); `nm -S` on the symbol build gives slightly different ones for the same functions, because it includes alignment padding.
