# Chapter 36, exercise 2 — the message catalogue (milestone M2)

From the two lab scripts (`session1.txt`, `session2.txt`, run as guest and as admin through `capture.sh`):

| Direction | Message | Reply |
|---|---|---|
| S>C | `QTP/1 <8 hex>\n` (greeting, first) | |
| C>S | `AUTH <user> <8 hex>\n` | `OK welcome <user>\n` |
| C>S | `PUT <queue> <n>\n` + n bytes | `OK <id>\n` |
| C>S | `GET <queue>\n` | `MSG <id> <n>\n` + n bytes + LF, or `EMPTY\n` |
| C>S | `LEN <queue>\n` | `LEN <count>\n` |
| C>S | `PURGE <queue>\n` | `OK <count>\n` (admin) / `ERR 5 forbidden\n` (guest) |
| C>S | `QUIT\n` | `BYE\n` |
| C>S | any other word (the script's `raw FROB`) | `ERR 1 unknown command\n` |

Fields: ids start at 1000 and rise by one per stored message; queue names are short lower-case words; `PURGE` differs by user (found by running session 2 as `guest` and as `admin`). The catalogue is a hypothesis: the probes of exercise 4 test it. Rules R5-R9, R13 of `spec.md`.
