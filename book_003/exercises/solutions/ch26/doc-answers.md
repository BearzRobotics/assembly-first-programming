# Documentation exercise: PR_SET_NO_NEW_PRIVS

The statements of `prctl(2)` (`PR_SET_NO_NEW_PRIVS`; the Linux man-pages are not cached in `reference/manuals`, see https://man7.org/linux/man-pages/man2/prctl.2.html) and what `doc_nnp.zig` printed:

| statement | experiment | result |
|---|---|---|
| it can be set | `prctl(PR_SET_NO_NEW_PRIVS, 1)` | `SUCCESS`; `GET_NO_NEW_PRIVS` goes from 0 to 1 |
| it cannot be unset | `prctl(PR_SET_NO_NEW_PRIVS, 0)` | `INVAL`; the flag is still 1 |
| it is inherited and preserved across `execve` | `fork` then `execve("grep NoNewPrivs /proc/self/status")` | the new program reports `NoNewPrivs: 1` |

(The second row also shows the manual's wording: the call is only valid with the argument 1.)
