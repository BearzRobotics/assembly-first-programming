# Exercise 21.2: exit statuses

`check_ch21.py` runs each command with GNU coreutils and with `zu` and demands the same status. The convention (and what the
coreutils manuals call it): **0** success, **1** a failure of the work itself, **2** a usage error or trouble in `grep` and
`sort` (where 1 already means "no match" and "out of order").

| command | status |
|---|---|
| `cat nosuch` | 1 |
| `cat -x` | 1 |
| `grep zzz a.txt` | 1 |
| `grep alpha a.txt` | 0 |
| `grep alpha nosuch` | 2 |
| `grep [` | 2 |
| `sort -c unsorted.txt` | 1 |
| `sort -c sorted.txt` | 0 |
| `sort -x` | 2 |
| `head -n x a.txt` | 1 |
| `wc nosuch a.txt` | 1 |
| `true` | 0 |
| `false` | 1 |
| `seq 1 0 3` | 1 |
| `basename` | 1 |

Evidence: `for c in 'cat nosuch' 'grep zzz a.txt' ...; do $c; echo $?; done` in a directory with the chapter's fixtures
(`difftest.py` writes them: `python3 -c 'import difftest; difftest.fixtures(".")'`).
