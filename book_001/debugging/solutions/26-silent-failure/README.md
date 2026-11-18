# Solution — 26-silent-failure  (SPOILER)

**Symptom:** `./report > report.txt && echo done` prints `done` even when the report was never written. With a full disk the file is empty and the script carries on:

```console
$ ./report > /dev/full; echo $?
0
```

(`/dev/full` is a file that accepts opens and refuses every write with "No space left on device", which makes it the way to test this.)

**Diagnosis:** `strace` shows the failure that the program never looked at:

```console
$ strace -e trace=write ./report > /dev/full
write(1, "report: 3 characters saved\n", 27) = -1 ENOSPC (No space left on device)
+++ exited with 0 +++
```

The kernel said no, and the program exited with 0 anyway.

**Root cause:** the `write` system call returns its result in `rax`: the number of bytes written, or `-errno`. The program never read `rax` again. Chapter 21 made this rule for files (a call that can fail must be checked), and it applies equally to standard output, which is easy to forget because printing "never fails" in a terminal.

**Fix:** compare `rax` with the length and exit with status 1 if they differ (`solutions/26-silent-failure/report.asm`). That covers a negative `-errno` and a short write. The finished OSE program does the same in one place: `write_buf` in its checked-output build calls `write_all` and ends the program with status 1 and a message on standard error.

**Lesson:** an exit status is a promise to the next program in the pipeline. A script cannot tell success from failure unless the program does. Test the unhappy paths with `/dev/full`, a closed descriptor (`>&-`), and a reader that exits early (`| head -c 1`).
