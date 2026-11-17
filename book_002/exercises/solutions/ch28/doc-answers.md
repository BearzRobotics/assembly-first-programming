# Chapter 28, documentation exercise: chmod

From `man 1 chmod` (GNU coreutils 9.7), verified by `check_ch28.py` in a scratch directory.

1. `chmod -R go-rwx DIR` removes read, write and execute permission for the **group** and for **others**, on DIR and everything under it, leaving the owner's bits alone. In `chmod -R a+rX DIR`, the capital **`X`** sets the execute (search)
   bit only for **directories**, and for files that already have an execute bit for someone: a lower-case `x` would make every ordinary file executable.
2. A directory needs `x` (search) to **reach** anything inside it by name, and `r` to **list** its names. With `r` but no `x`: you can list the names but cannot open or stat the files. With `x` but no `r`: you cannot list, but you can open a file whose
   name you already know. So the one that lets you read a file whose name you know is **`x`**.
3. Experiment (one user, so the *owner's* bits stand in for "someone else's"): a directory `d` with a file `secret` (mode 644). With `d` at mode `0o100` (`--x`): `open("d/secret")` works and `os.listdir("d")` raises `PermissionError`.
   With `d` at mode `0o400` (`r--`): `os.listdir("d")` lists `secret`, and `open("d/secret")` raises `PermissionError`. With `chmod -R a+rX`, files stay non-executable and directories become searchable. What this protects: **another account** from reading the
   analysis room. What it does not: the **owner** (who can change the mode back) or **root**, or anyone who remembers what they saw.
