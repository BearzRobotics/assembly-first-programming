# Independent challenge: privilege separation

`challenge_privsep.zig` forks a child with two pipes. The parent reads the file (it is the one with the right to), sends the bytes down one pipe and waits for the answer on the other. The child:

1. allocates the memory it will need *before* the filter (a fixed 64 KiB buffer on its stack behind a `FixedBufferAllocator`: after the filter, `mmap` and `brk` are refused, so a normal allocator would kill it);
2. sets `no_new_privs` and installs the allowlist (`read`, `write`, `exit_group`; everything else kills the process);
3. reads the bytes, parses them with `parseV2` and writes `notes: N` (or `rejected: ERROR`) to the answer pipe.

For `0203616263` plus `00` (two notes) the parent prints `notes: 2`; for the truncated `0101` it prints `rejected: Truncated`. With `--misbehave` the child calls `open` after the filter is installed and the kernel kills it with `SIGSYS` (signal 31); the parent prints that the child was killed and keeps running. What this does and does not protect: a bug in the parser can no longer open a file or a socket, but it can still corrupt the child's own memory and send a wrong answer, so the parent must treat the answer as untrusted too.
