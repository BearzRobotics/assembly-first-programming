# Chapter 14, documentation exercise

1. **`strace -y`** prints, in angle brackets after each file descriptor, what it refers to: for a socket, `socket:[inode]` (for example
   `sendto(3<socket:[25830630]>, ...)`; the inode number changes from run to run); for a file, its path. **`-yy`** goes further and
   decodes the sockets: `sendto(3<TCP:[127.0.0.1:44444->127.0.0.1:18313]>, ...)`, both ends of the connection (the first port is the
   client's ephemeral port). The manual is `man 1 strace`, options `-y` and `-yy`.
2. **`O_CLOEXEC`** (`man 2 openat`): the descriptor is closed automatically if the process calls `execve`, so a child program does not
   inherit it. `fdwalk` used it for its last `open`: `strace -e trace=openat ./out/fdwalk` shows `O_RDONLY|O_CLOEXEC` for `/etc/passwd`.
3. **Signals that cannot be caught** (`man 7 signal`): **`SIGKILL`** and **`SIGSTOP`** (a handler for either is refused: Python's
   `signal.signal(signal.SIGKILL, ...)` raises `OSError: Invalid argument`). The default action of **`SIGCHLD`** is to **ignore** it, which is
   why a parent that does not care about its children sees nothing; `spawner`'s trace shows the signal being *delivered* (`--- SIGCHLD
   ---`) even though nothing was installed for it.

`check_ch14.py` runs each of these experiments.
