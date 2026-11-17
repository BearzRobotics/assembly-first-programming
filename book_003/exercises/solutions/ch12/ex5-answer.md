# Exercise 5: who may open it?

For a file you own, the owner bits alone decide (the first matching class wins, even when it is more restrictive than a later one):

| mode | read | write | why |
|---|---|---|---|
| 000 | no | no | no bits |
| 200 | no | yes | owner write only |
| 400 | yes | no | owner read only |
| 600 | yes | yes | |
| 040 | no | no | **you are the owner, so the group bits are never consulted** |
| 004 | no | no | same: the "other" bits are not consulted for the owner |

(These are the answers for an ordinary user; root passes every check.) `devperm` computes the decision from the mode and the process's user and
groups, asks the kernel through `faccessat`, and prints both; `check_ch12.py` requires them to agree on all six files and on `/etc/passwd`,
`/dev/null` and `/dev/zero`, which are decided by the other bits.
