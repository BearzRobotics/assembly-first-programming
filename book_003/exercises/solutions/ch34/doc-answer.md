# Documentation exercise: when may a process install a seccomp filter?

`man 2 seccomp` (Linux man-pages), under `SECCOMP_SET_MODE_FILTER`: the calling thread must have `CAP_SYS_ADMIN` in its user
namespace, "or the thread must already have the no_new_privs bit set"; otherwise the call "fails and returns EACCES". The reason
the page gives: an unprivileged process must not be able to apply a filter to a program with more privileges than its own (a set-uid
program that it then executes could be made to misbehave).

Experiment (`doc_experiment.py`, which calls the system call directly through `ctypes`, in a child process, with a filter that allows
everything): without `PR_SET_NO_NEW_PRIVS` the call returns -1 with errno 13 (`EACCES`); after `prctl(PR_SET_NO_NEW_PRIVS, 1, ...)`
the same call returns 0.

```values
without_no_new_privs = -1 errno 13
with_no_new_privs = 0
man_page_says_eacces = yes
```
