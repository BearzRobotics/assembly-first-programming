# Chapter 24, exercise 4: a stream has no messages

`python3 probe.py ./out/kvd pipelined` sends `HELLO`, `SET` and `GET` in **one** `send`, and gets three answers back (`WELCOME`, `OK`, `VALUE 'v'`): the server found the frame boundaries from the
length field, not from how the bytes arrived. In the strace of the client (`./demos.sh tcp_strace`) every answer is read in two steps: `read(3, ..., 4)` (the header) and then `read(3, ..., n + 1)`
(payload and checksum): the signature of a **length-prefixed frame** (compare HTTP, which looks for the blank line, §24.8). The recording proxy joins consecutive chunks in one direction, because the
way TCP cut the stream is timing, not meaning; `man 7 tcp` says it directly: "TCP does not preserve record boundaries." (Evidence: `check_ch24.py`, exercise 4.)
