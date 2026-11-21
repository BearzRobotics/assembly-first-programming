# Chapter 8, exercise 6: capabilities from the imports

`python3 -I imports.py out/curl-stripped` (all numbers from the `README`'s case study):

- **Start another program?** No evidence of it. The *processes* group has only `sigaction` and `signal`: no `fork`, `vfork`, `execve`, `system` or `popen`. A program cannot call a library function it does not import (unless it uses `dlopen` or a raw system call: the import list is silent about those, so the answer is "not in the easy way").
- **Read a user's password-file entry?** Yes: `getpwuid` (and `geteuid`) are imported (the *environment* group).
- **Open a socket?** Yes: `socket`, `connect`, `bind`, `getsockopt`, `setsockopt`, `getaddrinfo`, `poll`, `select`, `send`, `recv` (the *network* group). That is the evidence for "this program talks to a network".
