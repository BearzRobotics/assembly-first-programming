# Solution — 21-copy-too-much  (SPOILER)

**Symptom:** the program reports nothing wrong and the exit status is 0, but the copy is the wrong size. Copying a 13-byte file (`Hello, world` and a newline) produced a **4096-byte** file; `cmp` says the original ends after byte 13, and the rest of the copy is zero bytes. A 5,000-byte file became 8,192 bytes: the first 5,000 bytes are right, followed by 3,192 bytes of old data. `ls -l` on the two files shows it at once; `cmp a.txt b.txt` says `EOF on a.txt after byte 13`.

**Root cause:** the program writes `BUFSZ` bytes (the size of its buffer, 4096) after every `read`, instead of the number of bytes `read` **returned**. A read returns however much it got: 13 bytes for the small file, 4096 and then 904 for the 5,000-byte file. The buffer after a short read holds the new bytes **followed by whatever was already there**: zeros the first time, and the unchanged tail of the previous chunk after that. All of it was written.

**How to see it:** `strace` prints the two sizes side by side:

```text
read(3, "Hello, world\n", 4096)         = 13
write(4, "Hello, world\n\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0"..., 4096) = 4096
read(3, "", 4096)                       = 0
```

The first number after `read` is the count that was *asked for* (4096), and the number after the `=` is what came back (13). The `write` was given 4096. In LLDB: `breakpoint set -n write_all -K false`, then `process launch -- SRC DST`; at the stop `p/d $rdx` prints 4096, the count about to be written, although the read returned 13 (`p/d $edi` is 4, the destination's file descriptor). GDB: `break write_all`, `run SRC DST`, `p $rdx`.

**Fix:** the count for the write is the return value of the read: `mov rdx, rax` right after the check for errors and end of file (`fixed.asm`; the `chapters/21-files/copyfile.asm` listing has this line, with a comment). The copy is then byte-for-byte identical (`cmp` is silent) for files of every size, including 0 bytes and exactly 4096.

**Lesson:** a system call's return value is part of its answer. `read` returns how many bytes it delivered, and "how many I asked for" is only a ceiling. The same rule is why `write_all` loops: `write` also returns a count that may be smaller than the request. Whenever a call reports a count, the code that follows must use *that* count.
