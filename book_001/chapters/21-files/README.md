# Chapter 21 — Files and Persistence

**Prerequisites:** Chapters 2 (streams, `strace`), 6 and 10 (`read`, `write`, and validating input), 12 (records), 14 (the heap), and 15 (the party as a `vec`).

**By the end of this chapter you can:**
- Open, read, write, and close files with system calls, and explain what a **file descriptor** is.
- Explain why `read` and `write` can transfer **fewer bytes than you asked for**, observe it with `strace`, and write the loops that handle it.
- Report system-call failures: decode `-errno`, print the message on standard error, and exit with a meaningful status.
- Design a **file format** (text or binary), write it down as a specification, and give it a version.
- **Save** safely: write a new file, flush it, and rename it over the old one, so a crash cannot leave a half-written file.
- **Load** defensively: check the whole file before changing anything, and report the line and the reason when it is wrong.
- Give the OSE party `s` (save) and `l` (load).

## 21.1 Files, and what the kernel gives you

A **file** is a named, persistent sequence of bytes. Persistent means it is still there after the program ends, and after the machine is switched off: until now every number the OSE manager held vanished at `q`. The kernel owns the disk, so a program cannot touch a file directly (Chapter 1): it asks.

The kernel answers with a small number, a **file descriptor**, that stands for "the file you opened". You met three of them in Chapter 2: 0 (standard input), 1 (standard output), and 2 (standard error) are open before your program starts, and `mov rdi, 1` in `hello` meant "write to descriptor 1". When you open a file you get the **lowest unused number**, so the first file a program opens is descriptor 3 (`strace` shows `= 3` below). Every later call says which file by passing that number.

The same descriptor idea covers more than files on a disk: a terminal, a pipe, and a device such as `/dev/full` are all read and written with the same calls. That uniformity is why `./hello > out.txt` works with no change to `hello`: the shell opens the file and puts it where descriptor 1 was.

## 21.2 The system calls

| Call (number) | Arguments (`rdi`, `rsi`, `rdx`) | Returns | Does |
|---|---|---|---|
| `open` (2) | `path`, `flags`, `mode` | a file descriptor | open or create a file; `path` is a zero-terminated string |
| `read` (0) | `fd`, `buffer`, `count` | bytes read; **0 at the end of the file** | copy up to `count` bytes into `buffer` |
| `write` (1) | `fd`, `buffer`, `count` | bytes written | copy `count` bytes from `buffer` |
| `close` (3) | `fd` | 0 | release the descriptor |
| `lseek` (8) | `fd`, `offset`, `whence` | the new position | move the read/write position; `SEEK_END` (2) with offset 0 returns the file's size |
| `rename` (82) | `oldpath`, `newpath` | 0 | give a file a new name, replacing any file already called that |
| `fsync` (74) | `fd` | 0 | make the kernel write the file's data to the disk |
| `unlink` (87) | `path` | 0 | remove a name |

All of them return a **negative number** on failure: the negated error number, as Chapter 2 §2.8 showed (`-2` is `ENOENT`). Appendix D §D.2 has the numbers and §D.4 the errors; `man 2 open` and the others are the authority, and each name below is a "Look it up".

`open`'s second argument is a set of **flags** combined with `|`, and the third, the `mode`, is used only when the file is created:

| Flag | Octal | Meaning |
|---|---|---|
| `O_RDONLY`, `O_WRONLY` | `0`, `01` | open for reading only / writing only |
| `O_CREAT` | `0100` | create the file if it does not exist (uses `mode`) |
| `O_TRUNC` | `01000` | if it exists, empty it |
| `O_EXCL` | `0200` | with `O_CREAT`: fail if the file already exists |
| `O_APPEND` | `02000` | every write goes to the end of the file |

The `mode` is the file's **permission bits**, which `ls -l` shows as `rw-r--r--`: three groups of three bits (read 4, write 2, execute 1) for the owner, the group, and everyone else. `rw-r--r--` is `6 4 4`, and octal is the natural way to write it: `0644` (Chapter 3). The kernel subtracts the user's **umask** (`umask` prints `0022` on my machine, which removes write permission for group and others), so asking for `0666` and for `0644` gives the same file here.

> **Look it up.** `man 2 open` ([open(2)](https://man7.org/linux/man-pages/man2/open.2.html)): the flags, and the sentence "the file descriptor returned by a successful call will be the lowest-numbered file descriptor not currently open for the process". Also `man 2 read` ([read(2)](https://man7.org/linux/man-pages/man2/read.2.html)), `man 2 close` ([close(2)](https://man7.org/linux/man-pages/man2/close.2.html)), `man 2 lseek` ([lseek(2)](https://man7.org/linux/man-pages/man2/lseek.2.html)), `man 2 umask` ([umask(2)](https://man7.org/linux/man-pages/man2/umask.2.html)), and `man 7 inode` ([inode(7)](https://man7.org/linux/man-pages/man7/inode.7.html)) for what a file's mode is. Constants: Appendix D §D.3.

The Chapter 21 helpers are in [`lib/file.inc`](../../projects/ose-character-manager/lib/file.inc) and [`lib/file_functions.inc`](../../projects/ose-character-manager/lib/file_functions.inc): `file_open`, `file_close`, `write_all`, `read_all`, `file_load`, `file_save`, `write_err_z`, and `errno_name`. They follow the System V convention (Chapter 9) and report failure as `-errno`. We build up to them in the next sections.

## 21.3 Reading in pieces: `countfile`

File: [`countfile.asm`](countfile.asm). It opens the file named on the command line (`argv[1]`, Chapter 10) and counts its bytes and lines. The heart is a loop around `read`:

```gas
.L_start_read:
    xor   eax, eax                  # read(fd, buf, BUFSZ)
    mov   edi, ebx
    lea   rsi, [rip + buf]
    mov   edx, BUFSZ
    syscall
    test  rax, rax
    js    .L_start_read_failed
    jz    .L_start_eof              # 0 bytes: the end of the file
    add   r13, rax                  # rax may be anything from 1 to BUFSZ
    ...                             # count the newline bytes among the rax bytes just read
    jmp   .L_start_read
```

Three outcomes are possible, and the code handles each: a **negative** result is an error; **zero** means the end of the file (not an error: you have read it all); a **positive** result is the number of bytes now in the buffer, **which may be less than `BUFSZ`**. The buffer is only 16 bytes on purpose, so even a short file needs several reads.

<!-- expect: printf 'one\ntwo\nthree\n' | ./countfile /dev/stdin => 14 bytes, 3 lines -->
<!-- expect: printf 'one\ntwo\nthree\n' | strace -e trace=read ./countfile /dev/stdin 2>&1 => read(3, "one\ntwo\nthree\n", 16)        = 14 -->
<!-- expect: printf 'one\ntwo\nthree\n' | strace -e trace=read ./countfile /dev/stdin 2>&1 => read(3, "", 16)                         = 0 -->
```console
$ printf 'one\ntwo\nthree\n' > c.txt
$ ./countfile c.txt
14 bytes, 3 lines
$ strace -e trace=read ./countfile c.txt
read(3, "one\ntwo\nthree\n", 16)        = 14
read(3, "", 16)                         = 0
```

(Descriptor 3, the first one `open` returned. The number after the `=` is what `read` returned; the last number in the parentheses is what was asked for.) The first `read` returned 14 of the 16 it was allowed, because the file *ended*. The second returned 0: end of file.

**`read` may return less than you asked for even when more is coming.** The manual says so in plain words: "It is not an error if this number is smaller than the number of bytes requested; this may happen for example because fewer bytes are actually available right now (maybe because we were close to end-of-file, or because we are reading from a pipe, or from a terminal), or because `read()` was interrupted by a signal" (`man 2 read`). A pipe makes it visible. This sends three bytes, waits, then sends four more:

<!-- expect: printf 'abcdef\n' | ./countfile /dev/stdin => 7 bytes, 1 lines -->
```console
$ (printf 'abc'; sleep 0.3; printf 'def\n') | strace -e trace=read ./countfile /dev/stdin
7 bytes, 1 lines
read(3, "abc", 16)                      = 3
read(3, "def\n", 16)                    = 4
read(3, "", 16)                         = 0
```

Three reads, not one: the reader got what had arrived. A program that called `read` once and assumed it had the whole input would count 3 bytes. This is why Chapter 10's `read_line` loops byte by byte until it sees the newline, and why `read_all` in the library keeps going until `read` returns 0.

**The buffer size is a cost, not a correctness question** (as long as the loop is right). I changed `BUFSZ` and counted the `read` calls for a 1,000-byte file with `strace`:

| `BUFSZ` | `read` calls |
|---|---|
| 1 | 1001 |
| 16 | 64 |
| 4096 | 2 |

Every system call has a fixed cost (the switch into the kernel and back, Chapter 1), so reading one byte at a time is a thousand times the calls. That is the reason C's `stdio` and Python's `open` read in blocks of thousands of bytes (§21.14). `countfile` is checked against `wc` for files of 0, 1, 15, 16, 17, 31, 32, 33, 4095, 4096, 4097, 8192, and 100,000 bytes: all equal (`make test`).

## 21.4 Writing, and copying: `copyfile`

File: [`copyfile.asm`](copyfile.asm), used as `./copyfile SOURCE DESTINATION`. It opens the source with `O_RDONLY`, opens the destination with `O_WRONLY | O_CREAT | O_TRUNC` and mode `0644` (create it, or empty it if it exists), then repeats *read a piece, write that piece* until `read` returns 0.

```gas
    mov   rdx, rax                  # write EXACTLY as many bytes as were read
    mov   edi, r14d
    lea   rsi, [rip + buf]
    call  write_all
```

That `mov rdx, rax` is the line the broken program of §21.12 gets wrong: the count to write is what `read` **returned**, never the size of the buffer. A short last piece must not be padded out with whatever else was in the buffer.

**`write` can be partial too.** `man 2 write` says: "such partial writes can occur for various reasons; for example, because there was insufficient space on the disk device to write all of the requested bytes, or because a blocked `write()` to a socket, pipe, or similar was interrupted by a signal handler after it had transferred some". The cure is a loop that continues where `write` stopped:

```gas
write_all:
    ...
.Lwrite_all_again:
    test  r13, r13
    jz    .Lwrite_all_done
    mov   eax, 1                    # write(fd, p, left)
    mov   edi, ebx
    mov   rsi, r12
    mov   rdx, r13
    syscall
    cmp   rax, -EINTR               # interrupted by a signal before writing anything: just try again
    je    .Lwrite_all_again
    test  rax, rax
    js    .Lwrite_all_out           # any other negative result is an error: pass it on
    jz    .Lwrite_all_zero          # 0 bytes written for a non-zero request should not happen: do not loop forever
    add   r12, rax                  # advance past what was written ...
    sub   r13, rax                  # ... and ask for only what is left
    jmp   .Lwrite_all_again
```

`r12` is the next byte to write and `r13` the number left. On success `write_all` returns 0 ("everything was written"); on failure the negative error. The special case `-EINTR` (error 4) means "interrupted by a signal before anything was written": it is not a failure, just try again. And a result of 0 for a non-zero request should not happen; the code treats it as an I/O error rather than looping forever. `read_all` has the same shape for reading.

**`close` can fail, and then the data may be lost.** On some file systems a write error is only reported when the file is closed, so `copyfile` closes the destination first and checks the result (`test rax, rax / js`). Ignoring a failed `close` is the file-I/O version of ignoring a failed `read`.

<!-- expect: head -c 10000 /dev/urandom > /tmp/p21a.bin && ./copyfile /tmp/p21a.bin /tmp/p21b.bin && cmp /tmp/p21a.bin /tmp/p21b.bin && echo identical; rm -f /tmp/p21a.bin /tmp/p21b.bin => identical -->
```console
$ head -c 10000 /dev/urandom > a.bin
$ ./copyfile a.bin b.bin && cmp a.bin b.bin && echo identical
identical
```

(Tested for files of 0 to 100,000 bytes, around the 4096-byte buffer size: all copies identical by `cmp`.)

## 21.5 When it fails

Every call in this chapter can fail, and each of these is a failure I made `copyfile` produce:

<!-- expect: ./copyfile /nonexistent out 2>&1 => copyfile: cannot open /nonexistent: No such file or directory -->
<!-- expect: ./copyfile countfile.asm /nonexistent/dir/x 2>&1 => copyfile: cannot create /nonexistent/dir/x: No such file or directory -->
<!-- expect: ./copyfile countfile.asm /dev/full 2>&1 => copyfile: cannot write /dev/full: No space left on device -->
<!-- expect: ./copyfile countfile.asm /proc/version 2>&1 => copyfile: cannot create /proc/version: Permission denied -->
<!-- expect: ./copyfile 2>&1 => usage: copyfile SOURCE DESTINATION -->
```console
$ ./copyfile /nonexistent out
copyfile: cannot open /nonexistent: No such file or directory
$ ./copyfile hello.asm /nonexistent/dir/x
copyfile: cannot create /nonexistent/dir/x: No such file or directory
$ ./copyfile hello.asm /dev/full
copyfile: cannot write /dev/full: No space left on device
$ ./copyfile hello.asm /proc/version
copyfile: cannot create /proc/version: Permission denied
$ ./copyfile hello.asm
usage: copyfile SOURCE DESTINATION
```

(`/dev/full` is a special file on which every write fails with "no space left": a safe way to test the disk-full path without filling a disk.) Four habits make these messages useful, and all four are in the code:

- **Say what you were doing and to what**: "cannot open /nonexistent", not just "error".
- **Say why, in words.** The kernel's answer is a number (`-2`). `errno_name` in the library is a table of pairs (error number, message) searched from the top, as in Chapter 13, with a catch-all at the end; the messages are the C library's own (`man 3 errno`, Appendix D §D.4).
- **Write errors to standard error** (descriptor 2, `write_err_z`), not standard output, so that `./copyfile a b > log.txt` leaves the message on the screen instead of hiding it in the log (Chapter 2).
- **Give a meaningful exit status**: 0 for success, 1 for "I tried and failed", 2 for "you used me wrongly" (the usage message). `echo $?` shows it; scripts depend on it.

## 21.6 Designing a file format

The party must survive the program, so it needs a **file format**: an agreed layout of bytes that one version of the program writes and a later one reads. There are two families.

**Binary** formats store the bytes of memory more or less as they are. The Brannoc Thistledown record of Chapter 12 is 52 bytes; four characters are 208. That is compact and fast to read, and it has these problems:

- the layout is *whatever the program's memory layout was*: change a field's size or the padding (Chapter 12) and old files are unreadable;
- byte order matters: a file written on a big-endian machine reads wrongly on this one (Chapter 3);
- a person cannot read it, edit it, or `diff` two of them; one wrong byte is silent corruption.

**Text** formats store numbers and names as characters. My four starting characters take **518 bytes** as text against 208 as binary, about two and a half times larger, and in return:

- you can open the file in any editor and see what it says, and `diff`/`git` can compare two saves;
- it does not depend on byte order or padding;
- unknown or damaged data is visible, and the program can say *which line* is wrong.

For a program that saves a handful of characters, readability wins easily; for a database of millions of records, size and speed would. (The book decided on a text format in `decisions.md`, item 4.) The format is **INI-style**: `key=value` lines grouped under `[section]` headers. This is the format the program writes (the file the first save above produced, shortened to the first character):

```text
# OSE character manager save file
format=1
current=0

[character]
name=Brannoc Thistledown
class=Fighter
level=1
xp=0
hp=8
hp_max=8
str=10
int=12
wis=14
dex=9
con=15
cha=11
```

A format needs a **specification**, written down where the code's author and the next reader can both find it. Here it is (it is also the comment at the top of [`persist.inc`](../../projects/ose-character-manager/ch21-persistence/persist.inc)):

| Rule | Detail |
|---|---|
| Lines | text, ASCII, each ending with a newline (byte 10) |
| Comments, blank lines | a line starting with `#` is ignored; so is an empty line |
| First line with content | must be `format=1`. This **version number** is what lets a future version 2 be told apart from version 1 |
| `current=N` | optional, before the first `[character]`; the number (from 0) of the current character; must name a character in the file |
| `[character]` | starts a character; every character has each of the 12 keys below, exactly once, in any order |
| `key=value` | the value is **everything after the first `=`** (names may contain `=`, `#`, and spaces, including at the ends) |
| `name` | 1 to 32 printable ASCII characters (codes 32 to 126) |
| `class` | exactly `Fighter`, `Cleric`, `Magic-User`, or `Thief` |
| `level` | 1 to 14 |
| `xp` | 0 to 4294967295 |
| `hp`, `hp_max` | `hp_max` 1 to 65535; `hp` 0 to 65535 and not above `hp_max` |
| `str` `int` `wis` `dex` `con` `cha` | 3 to 18 each |
| Anything else | an error: unknown keys, repeated keys, unknown sections, text outside a section |

Notice what the specification refuses as well as what it allows. It is **strict**: no unknown keys, no repeats, ranges everywhere. A strict reader finds a corrupted or hand-edited file at once, with a line number. The cost is that adding a key later means a new version number. That is the right trade for a small program, and the version number is what makes it possible.

## 21.7 Saving safely

The obvious way to save is to open the file with `O_TRUNC` and write into it. Think about what that does if the program crashes, the power fails, or the disk fills **half way through**: the old file was emptied when it was opened, and the new one is incomplete. The player has lost their party. A save routine's first duty is *never to destroy the only good copy before the new one is complete*.

The recipe (it is `file_save` in the library) is: **write a new file next to the old one, then rename it over the old one.**

1. Write the new contents to `party.ini.tmp` (created, or emptied if a crashed save left one behind).
2. `fsync` it: make the kernel put the data on the disk, not just in its memory.
3. `close` it, checking for errors.
4. `rename("party.ini.tmp", "party.ini")`.

`rename` is the key. `man 2 rename`: "If newpath already exists, it will be atomically replaced, so that there is no point at which another process attempting to access newpath will find it missing." In one step the name `party.ini` stops meaning the old contents and starts meaning the new ones. If anything fails before step 4, `party.ini` is exactly as it was; if it succeeds, it is the complete new file. There is no moment when it is half of each. `strace` shows the sequence the program really makes:

<!-- expect: rm -f /tmp/p.ini /tmp/p.ini.tmp /tmp/p21.st; printf 's\n/tmp/p.ini\nq\n' | strace -e trace=open,fsync,rename -o /tmp/p21.st ../../projects/ose-character-manager/ch21-persistence/character > /dev/null; grep -E 'p.ini|fsync|rename' /tmp/p21.st; rm -f /tmp/p.ini /tmp/p21.st => open("/tmp/p.ini.tmp", O_WRONLY|O_CREAT|O_TRUNC, 0644) = 3 -->
<!-- expect: rm -f /tmp/p.ini /tmp/p.ini.tmp /tmp/p21.st; printf 's\n/tmp/p.ini\nq\n' | strace -e trace=open,fsync,rename -o /tmp/p21.st ../../projects/ose-character-manager/ch21-persistence/character > /dev/null; grep -E 'p.ini|fsync|rename' /tmp/p21.st; rm -f /tmp/p.ini /tmp/p21.st => fsync(3)                                = 0 -->
<!-- expect: rm -f /tmp/p.ini /tmp/p.ini.tmp /tmp/p21.st; printf 's\n/tmp/p.ini\nq\n' | strace -e trace=open,fsync,rename -o /tmp/p21.st ../../projects/ose-character-manager/ch21-persistence/character > /dev/null; grep -E 'p.ini|fsync|rename' /tmp/p21.st; rm -f /tmp/p.ini /tmp/p21.st => rename("/tmp/p.ini.tmp", "/tmp/p.ini")  = 0 -->
```console
$ printf 's\n/tmp/p.ini\nq\n' | strace -e trace=open,fsync,rename -o st.txt ./character
$ grep -E 'p.ini|fsync|rename' st.txt
open("/tmp/p.ini.tmp", O_WRONLY|O_CREAT|O_TRUNC, 0644) = 3
fsync(3)                                = 0
rename("/tmp/p.ini.tmp", "/tmp/p.ini")  = 0
```

(The tests check this order automatically, with `strace`.) If the write or the `fsync` fails, `file_save` removes the half-written `.tmp` file with `unlink` and passes the error up; the tests confirm that a failed save leaves an existing file byte-for-byte unchanged (the directory was made read-only so the temporary file could not be created) and that no `.tmp` file is left behind.

**What this does not promise.** `fsync` flushes the *file*. The manual adds: "Calling `fsync()` does not necessarily ensure that the entry in the directory containing the file has also reached disk. For that an explicit `fsync()` on a file descriptor for the directory is also needed." So after a power failure the rename itself might not have reached the disk, leaving the old file; that is still a *good* file, just an older one. Programs that need the new file to be durable also `fsync` the directory; ours does not, and says so. The same recipe is what other languages' libraries offer (§21.14: Python's `os.replace`, Rust's `fs::rename`), though not always with the `fsync` step.

> **Look it up.** `man 2 rename` ([rename(2)](https://man7.org/linux/man-pages/man2/rename.2.html)): atomic replacement, and what it requires (both names on the same file system). `man 2 fsync` ([fsync(2)](https://man7.org/linux/man-pages/man2/fsync.2.html)): what is and is not flushed. `man 2 unlink` ([unlink(2)](https://man7.org/linux/man-pages/man2/unlink.2.html)).

## 21.8 Loading carefully

Loading is Chapter 10 again, with a file for the keyboard: *treat the input as possibly wrong, and do not change the program's state until all of it is valid.*

**Reading the file.** `file_load(path)` opens the file and asks its size with `lseek(fd, 0, SEEK_END)` (which returns the position of the end, i.e., the size), rewinds, allocates `size + 1` bytes from the heap (Chapter 14; the extra byte holds a zero that ends the text), and calls `read_all`. It refuses files over 1 MiB (error `EFBIG`, "File too large"): a character takes about 100 to 150 bytes of text, so a party would need thousands of characters to reach that size, and a huge file is more likely a mistake than a party. It returns the buffer and the length, or `0` and `-errno`; the caller must free the buffer.

**One table, two directions.** The twelve keys and where each lives in a character record (Chapter 12) are described once, in a **table** in `persist.inc`:

```gas
.macro keyrow key, kind, off, size, min, max
    .quad \key
    .long \kind, \off, \size, \min, \max, 0
.endm
key_table:
    keyrow k_name, 1, character.name_len, 1, 0, 0
    keyrow k_class, 2, character.class_id, 1, 0, 0
    keyrow k_level, 0, character.level, 1, 1, 14
    keyrow k_xp, 0, character.xp, 4, 0, 0xFFFFFFFF
    keyrow k_hp, 0, character.hp_cur, 2, 0, 65535
    keyrow k_hp_max, 0, character.hp_max, 2, 1, 65535
    keyrow k_str, 0, character.scores+0, 1, 3, 18
    ...
```

Each 32-byte row holds the key's text, its **kind** (a number, the name, or the class), the record offset, the size in bytes, and the minimum and maximum. **Saving** walks the table in order and writes `key=value` for each row; **loading** looks each line's key up in the table and uses the same row to check the range and store the value. Adding a field to the format means adding a row; there is no way for the writer and the reader to disagree about the order, the names, or the ranges. (Tables that drive code, rather than long chains of `cmp` and `je`, are the data-structure idea of Chapters 7 and 13 applied to a parser.)

**The parser.** `parse_save` walks the text one line at a time. For each line, `parse_line` decides: blank or `#` comment, ignore; `[character]`, finish the previous character (it must have all 12 keys and `hp` not above `hp_max`) and start a fresh zeroed record; otherwise find the first `=` and treat the line as `key=value`. A bitmask records which of the 12 keys the current character has had, so a repeated key is caught the moment it appears and a missing key when the section ends. Every failure returns a **reason code** and the **line number**; the table of 14 messages is in `persist.inc`. Each failure is a specific sentence, like Chapter 10's validation, for example:

```text
Could not load that file. Nothing was changed. Line 14: hp is larger than hp_max.
Could not load that file. Nothing was changed. Line 15: unknown key.
Could not load that file. Nothing was changed. Line 13: the character above is missing a key.
Could not load that file. Nothing was changed. Line 5: a whole number in the allowed range was expected.
Could not read /tmp/q/nope.ini: No such file or directory.
```

**Nothing is changed until everything is valid.** The parser does not touch the real party. It builds the new party in a **second `vec`** (`ps_vec`) while it reads. Only after the last line has been accepted does `load_party` free the old party, copy the new vec's description over it, discard the undo stack (its entries mention positions in the *old* party, so they would corrupt the new one), and set the current character. On any failure it frees the half-built vec and returns; the party is exactly as it was. This is what the "Nothing was changed" in the messages promises, and the tests check it for every bad file (§21.9).

> The pattern is "**build on the side, then swap**". It is the in-memory version of the `write a new file, then rename` of §21.7, for the same reason: a failure half way must not destroy the only good copy.

## 21.9 OSE milestone: save and load

Directory: [`projects/ose-character-manager/ch21-persistence/`](../../projects/ose-character-manager/ch21-persistence/)

Two new menu choices:

- **s) Save the party to a file.** Asks for a file name (1 to 200 printable characters; a bad name or end of input is refused with a message), serializes the party into a byte `vec`, and calls `file_save`. It reports "Saved N characters to FILE." or why it could not.
- **l) Load a party from a file.** Asks for a file name, reads and checks the whole file as in §21.8, and reports "Loaded N characters from FILE." or why not.

<!-- expect: cd /tmp && printf 's\nparty.ini\nr\nPip Underbough\nl\nparty.ini\n8\nq\n' | $OLDPWD/../../projects/ose-character-manager/ch21-persistence/character 2>&1; rm -f /tmp/party.ini => Saved 4 characters to party.ini. -->
<!-- expect: cd /tmp && printf 's\nparty.ini\nr\nPip Underbough\nl\nparty.ini\n8\nq\n' | $OLDPWD/../../projects/ose-character-manager/ch21-persistence/character 2>&1; rm -f /tmp/party.ini => Removed Pip Underbough. The party now has 3 characters. -->
<!-- expect: cd /tmp && printf 's\nparty.ini\nr\nPip Underbough\nl\nparty.ini\n8\nq\n' | $OLDPWD/../../projects/ose-character-manager/ch21-persistence/character 2>&1; rm -f /tmp/party.ini => Loaded 4 characters from party.ini. -->
```console
$ printf 's\nparty.ini\nr\nPip Underbough\nl\nparty.ini\n8\nq\n' | ./character
...
File name to save to: Saved 4 characters to party.ini.
Name to remove: Removed Pip Underbough. The party now has 3 characters.
File name to load from: Loaded 4 characters from party.ini.
1. Brannoc Thistledown (level 1)  <- current
2. Isolde Verrane (level 2)
3. Pip Underbough (level 1)
4. Zenobar the Grey (level 3)
```

<!-- expect: ls ../../projects/ose-character-manager/ch15-collection/tests/*.in | wc -l => 25 -->
<!-- expect: ls ../../projects/ose-character-manager/ch21-persistence/tests/*.in | wc -l => 27 -->
<!-- expect: cd ../../projects/ose-character-manager/ch21-persistence && python3 -I tests/check_load.py 2>&1 | head -1 => 37 -->
Pip was removed after the save, and loading the saved file brought the party back. All of Chapter 15's behavior is unchanged (the 25 old input/output tests pass with only the two new menu lines different, and with the two new session tests the directory holds 27), and the new tests are, in the order the Makefile runs them:

- **A bad-file corpus.** 37 deliberately wrong files, one for each way the specification can be violated (a missing `format=1`, CRLF line ends, a duplicate key, a level of 15, a 33-character name, a lower-case class, a missing key in the second character, `current` beyond the party, and so on). Each must be rejected with the right line number and message, *and* the party listed afterwards must still be the starting party. Four unusual but **valid** files must load: keys in another order with comments and blank lines, an empty party, a file with no `current` line, and a file with no newline at the end. A missing file, a directory, and a file over 1 MiB must be reported.
- **A round-trip fuzz test.** For six seeds, 100 random parties each (0 to 20 characters, names of random printable characters including `=`, `#`, `[`, and spaces at the edges, and every field at its extremes): Python writes the party in the canonical format, the program loads it and lists it, and then **saves it again**. The listing must match Python's expectation, and the file the program writes must be **byte for byte identical** to the one Python wrote. 600 parties pass. That test is why I trust the table-driven writer and reader agree.
- **The save path.** Missing directory, over-long and empty file names, a directory as the target, a read-only directory, overwriting an existing file, no leftover `.tmp` file, mode `0644`, and the system-call order from `strace`.
- **Two session tests** in the style of the earlier chapters: loading clears the undo stack (`Nothing to undo.` after a load), and a save and load in one session preserves the current character.

Altogether `make test` runs 55 checks and they pass.

## 21.10 Guided exercises

1. **Refuse to overwrite.** Change `copyfile` so that it will not replace an existing destination: use `O_EXCL` instead of `O_TRUNC`. Run it twice. What does the second run say, and what error number is it? (`man 2 open` describes `O_EXCL`.)
2. **Count words.** Make `countfile` also count **words**: runs of characters that are not white space (space, and the control codes 9 to 13). A word can be cut in two by the 16-byte pieces, so the program must remember, from one `read` to the next, whether it is inside a word. Compare with `wc -w` on text files with long words and odd spacing.
3. **How many reads?** Rebuild `countfile` with `BUFSZ` set to 1, 16, and 4096 and use `strace -e trace=read` to count the `read` calls for a 1,000-byte file. Do you get the numbers in §21.3? Predict first. What does `strace -c` say about the time spent?
4. **A log that only grows.** Write `applog FILE TEXT`, which adds TEXT and a newline to the end of FILE, creating it if needed. Run it twice. Which `open` flag guarantees that earlier lines are never erased?

## 21.11 Independent challenge

**Your own `wc`.** Write a program that takes any number of file names on the command line and prints, for each, the number of **lines, words, and bytes**, then a **total** line if there is more than one file: `LINES WORDS BYTES NAME`. Keep going when a file cannot be opened (report it on standard error, count the others), and exit with status 1 if any file failed. Compare your output with `wc -l -w -c` on files of awkward sizes (0, 1, and sizes around your buffer size) and on several files at once.

## 21.12 Broken program

[`debugging/broken/21-copy-too-much/`](../../debugging/broken/21-copy-too-much/) is a file copier. It reports no errors and exits with status 0. Copy a 13-byte file with it and look at the result with `ls -l` and `cmp`. Then run it under `strace` and compare the number that each `read` **returned** with the count in the `write` that follows. Write the root-cause explanation: which line is wrong, and why does the extra data look the way it does for a file larger than the buffer?

## 21.13 Documentation exercise

1. `man 2 read`: find what a return value of 0 means, and the sentence about a return value smaller than the count. List the three reasons the manual gives.
2. `man 2 write`: find the passage on **partial writes**. What does it tell the caller to do?
3. `man 2 rename`: what does it say about `newpath` already existing? Under what condition does `rename` fail with `EXDEV`? Why would `file_save` be wrong to put its temporary file in `/tmp` and the real file in the current directory?
4. `man 2 fsync`: what is and is not guaranteed after it returns? What would you add for the *directory*?
5. `man 2 open`: what does the manual say about the `mode` argument when `O_CREAT` is not given?

## 21.14 Summary

- Files are named sequences of bytes, reached through a **file descriptor**: a number from `open`, used by `read`, `write`, and `close`. 0, 1, and 2 are already open. Errors come back as `-errno`.
- `read` returns the number of bytes **delivered** (0 at the end of the file); it may be fewer than asked for, especially on pipes and terminals. `write` may also write fewer. Always loop, and always use the **returned** count.
- Check `close`. Report failures on standard error, with the action, the file, and the reason, and exit with a meaningful status.
- A file format is a specification: a version number, ranges, and rules for what is an error. Text formats trade size for readability, portability, and good error messages.
- **Save by writing a new file, flushing it, and renaming it over the old one**; a crash then leaves the old file or the complete new one. **Load by checking everything first and swapping only on success.**
- A table that describes the fields can drive both the writer and the reader, so the two cannot disagree.

## 21.15 Transfer

*Checked:* the code and results below come from the `ch21` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make ch21`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

**C**'s `stdio` (`fopen`, `fgetc`, `fclose`) is a layer of buffering over the same four calls. A program that wrote 10,000 characters with 10,000 separate `fputc` calls made only **three `write` system calls**, of 4096, 4096, and 1808 bytes; reading them back one `fgetc` at a time made four `read` calls (4096, 4096, 1808, and the 0 at the end). That is §21.3's buffer-size table put into the library: `stdio` buys the large block so you can think one character at a time. Failure is a null pointer plus the global `errno`: `fopen("/no/such/file", "r")` returned `(nil)` with `errno = 2 (No such file or directory)`, the same ENOENT as ours.

**Rust** returns failures as values: `File::open("/no/such/file")` gave `Err` of kind `NotFound`, with `raw_os_error = Some(2)` and the text `No such file or directory (os error 2)`. `write_all` is the same idea as ours (it loops over partial writes); on a 10,000-byte `Vec` it made one `write` of 10,000 bytes, and `read_to_string` made a `read` of 10,000 and a final read of 0. `fs::write` followed by `fs::rename` is the §21.7 recipe without the `fsync`: the trace shows `openat(…tmp…)`, `write`, `rename`, and no `fsync` (the standard library leaves flushing to disk to you).

**Python** wraps the same calls: `open()` of a missing file raised `FileNotFoundError` with `errno 2 ENOENT`. Doing the recipe by hand (`write`, `flush`, `os.fsync`, `os.replace`) showed `openat(…tmp…)`, `fsync(3)`, `rename(…)` in the trace, the same three calls as the OSE manager.

**Zig** passes the I/O interface explicitly, as it passed the allocator in Chapter 14. `dir.openFile` on a missing path returned `error.FileNotFound`, and the system call underneath was `openat(AT_FDCWD, "/no/such/file", …) = -1 ENOENT`.

The pattern across languages: *every* file API is the same four calls underneath, with buffering to make small operations cheap and an error model on top: a return code (C), an exception (Python), a value (Rust, Zig). What they cannot do for you is decide what a crash in the middle must leave behind. That is your design, as in §21.7.

**OSE milestone:** the party can be saved to and loaded from a documented text file; a failed save leaves the old file untouched, a bad file changes nothing and names the line and the reason, and 55 checks pass, including 600 random parties that load and save back to identical bytes.
