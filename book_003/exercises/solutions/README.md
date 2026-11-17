# Exercise solutions for Book 3 (SPOILERS)

Try the exercises first. Every answer here was produced by running the code it quotes (Zig 0.17.1), and each chapter's `check_chNN.py` re-runs it.

| Exercise | Result |
|---|---|
| ch01 ex1 | `hello_libc` opens libraries (`openat`) before its only `write`; `hello_raw` makes 12 Debug-runtime calls ending `write`, `exit_group`; checked by `check_ch01.py` |
| ch01 ex2 | writes through a buffer of N bytes take `ceil(1000 / (N + 1))` calls (1 for N >= 1000): the writer drains a full buffer together with the byte that did not fit; `ex2_chunks.zig` |
| ch01 ex3 | `ulimit -n 16` leaves 13 opens (3 standard descriptors); `ex3_fdfixed.zig` opens and closes 100,000 files with `defer` |
| ch01 ex4 | `x86_64-linux` x86-64, `aarch64-linux` AArch64, `riscv64-linux` RISC-V, `x86_64-windows` PE32+ (from `cross.sh`, not run) |
| ch01 ex5 | `open("/nonexistent/file")`: raw -2, libc -1 with errno 2 (`NOENT`); `ex5_errshape2.zig` |
| ch01 challenge | `challenge_bytecount.zig`: 64 KiB buffer, fewer than 64 system calls on 1 MiB (the Debug runtime alone is 12) |
| ch01 doc | `syscall(2)`: x86-64 arguments `rdi rsi rdx r10 r8 r9`; `doc_r10.zig` reads byte `3` with `pread64` through `r10` |
| ch02 ex1 | `write` 1, `getpid` 39, `openat` 257, `exit_group` 231, equal in `syscall_64.tbl` and `std.os.linux.SYS` (`ex1_tbl.py`) |
| ch02 ex2 | `ex2_pipe.zig`: the child sends 6 * 7 through a pipe; the parent prints `parent received: 42` |
| ch02 ex3 | `ex3_mprotect.zig`: read-write page allows the write, read-only kills the child with SIGSEGV, the parent still reads 7 (the child's write was to its own copy) |
| ch02 ex4 | `ex4_dirperm.zig`: opening `perm-dir/file.txt` is allowed for directory modes 0700 and 0100, denied (`Acces`) for 0600, 0400, 0000: search (x) permission, not read, is what matters |
| ch02 ex5 | `ex5_envget.zig`: scans `/proc/self/environ`; `B=2`, `C (unset)`, `A` is not a prefix match for `AB` |
| ch02 challenge | `challenge_procfds.zig`: `sleep: 5 open descriptors` for a `sleep` started with descriptors 3 and 4 open (uses `getdents64`) |
| ch02 doc | `pipe(7)`: 16 pages, 65,536 bytes; `F_GETPIPE_SZ` = 65536 and 65536 bytes accepted before `EAGAIN` (`doc_pipecap.zig`) |
| ch03 ex1 | plain struct 8 bytes (fields reordered), extern struct 12 with offsets 0 2 4 8, packed struct 8 bytes (64 bits); a `packed struct` of 1+3+4 bits is one byte (`ex1_layout.zig`) |
| ch03 ex2 | 1000 strings in one `ArenaAllocator` over a `DebugAllocator`: `16890 bytes of text, leaks: ok` (`ex2_arena.zig`) |
| ch03 ex3 | `parseHex` with `HexError`, `parseAll` with `errdefer`; `zig test ex3_errors.zig`: All 3 tests passed |
| ch03 ex4 | squares table and `Matrix(T, R, C)` with `transpose`, size asserted at compile time (`ex4_comptime.zig`) |
| ch03 ex5 | `ex5_cabi.zig` (`export fn zig_max`) built with `zig build-obj` and linked by `gcc` with `ex5_user.c`: `zig_max(3, 9) = 9, zig_max(-4, -7) = -4` |
| ch03 ex6 | `getrandom` (glibc 2.25) links against the default glibc and records `GLIBC_2.25`; with `-target x86_64-linux-gnu.2.17` the link fails: `undefined symbol: getrandom` |
| ch03 challenge | `challenge_ring.zig`: `Ring(T, N)`, four tests in `challenge_ring_tests.zig` (wraps 1000 times) |
| ch03 doc | `lib/std/heap/PageAllocator.zig` uses `mmap`; a 100-byte allocation becomes a 4096-byte mapping |
| ch04 ex1 | `check_workshop.sh` exits 0 and prints `ok zig 0.17.1`; with `PATH=/nonexistent` it prints `MISSING  gdb` and exits 1 |
| ch04 ex2 | `newproject.sh tally`, `src/lib/counter.zig` (`ex2_counter.zig`) re-exported from `src/lib.zig`; `zig build test`, `run -- a b` (`tally: 2 argument(s)`) and `docs` (index.html) work; breaking the counter test fails the build |
| ch04 ex3 | GDB: `len=4 items=10,20,30,40`, `returned=20`: 100 / 5; the divisor is `len + 1`; `ex3_fixed.zig` prints `average = 25` |
| ch04 ex4 | QEMU exit status `(value << 1) | 1`: 0x00 -> 1, 0x10 -> 33, 0x20 -> 65 |
| ch04 ex5 | the ELF entry point of `bug` equals the address of `start._start`; four `LOAD` segments; DWARF sections present |
| ch04 ex6 | `doccheck.py` reports `pub fn forgotten` in `undocumented.zig`; with `/// Does nothing.` added it passes |
| ch04 challenge | `challenge_sum.s`: a boot sector adding 1+2+3, printing `6`, exiting with status 13 (checked by `qemu-test.sh`) |
| ch04 doc | `isa-debug-exit,help` lists `iobase` and `iosize` but not the formula; `(val << 1) | 1` by experiment (value 0 gives status 1) |
| ch05 ex1 | `launch` says "killed by signal 9" for `sh -c 'kill -9 $$'`; the shell's `$?` for the same event is 137 = 128 + 9; `ex1-answer.md` |
| ch05 ex2 | `ex2_zombie.zig`: the unreaped child's `/proc/PID/stat` state is `Z`; after `wait4` the entry is gone (`NOENT`) |
| ch05 ex3 | `ex3_pipeline.zig`: `echo hello \| tr a-z A-Z` by fork, pipe2, dup2, execve prints `HELLO`; the write end must be closed in the parent and both children |
| ch05 ex4 | `ex4_sigchld.zig`: three children reaped by a `wait4(-1, WNOHANG)` loop in the SIGCHLD handler (signals do not queue) |
| ch05 ex5 | `ex5_primes.zig`: 9592 primes below 100000 with the chapter's thread pool (8 tasks, 4 workers) |
| ch05 ex6 | `ex6_deadlock.zig`: two futex mutexes taken in opposite orders; both threads are in state `S` inside system call 202 (futex), read from `/proc/self/task/TID/stat` and `.../syscall` |
| ch05 challenge | `challenge_restart.zig`: a restarting supervisor on `launcher.run`: fails twice, succeeds on run 3 |
| ch05 doc | `doc_fork_pending.zig`: fork(2): the child's pending set is empty (`ShdPnd` bit clear), the blocked mask is inherited (`SigBlk` bit set) |
| ch06 ex1 | `vmmap` on a background `sleep`: `[stack]`, `libc.so.6` in text/rodata/data pieces, `ld-linux`, many more mappings than the static `layout`; `ex1-answer.md` |
| ch06 ex2 | `ex2_stack_overflow.zig`: unbounded recursion, SIGSEGV caught on a `sigaltstack` (SA_ONSTACK); the handler's stack pointer is inside the alternate stack |
| ch06 ex3 | `ex3_read_then_write.zig`: reading 64 untouched pages costs 64 faults and leaves them present (shared zero page); writing them costs 64 more |
| ch06 ex4 | `ex4_cow_cost.zig`: 64 MiB touched, fork, the child writes 1638 pages: at least 1638 and fewer than 8192 child faults (from `wait4`'s rusage), parent unchanged |
| ch06 ex5 | `ex5_mapcount.zig`: 1000 lines (15890 bytes) counted through `mmap`, no `read` |
| ch06 challenge | `challenge_arena.zig`: 1 GiB reserved `PROT_NONE`+`NORESERVE`, committed 1 MiB at a time by `mprotect`; 5 MiB written = 1280 pages in memory; a 2 GiB request fails |
| ch06 doc | `doc_mmap_tail.zig`: mmap(2): zeroed tail of the last page, a write there leaves the file size, a page wholly past the end gives SIGBUS (signal 7) |
| ch07 ex1 | the aligned 10-byte request: first payload +144, next multiple of 64 is +192, header +176, a 48-byte free front gap, a 32-byte block, 224 free; `ex1-answer.md` |
| ch07 ex2 | `ex2-grow.zig`: grow with a free neighbour `true`, with a used neighbour `false`, shrink `true`, grow back `true` |
| ch07 ex3 | first fit 59 free blocks / largest 6944 / 30 more 512-byte blocks fit; best fit 42 / 24208 / 47; `ex3-answer.md` |
| ch07 ex4 | `ex4-doublefree.zig`: a wrapper refuses a double free (`DoubleFree`) and foreign or interior pointers (`NotMine`) |
| ch07 ex5 | `ex5-std.zig`: page_allocator, smp_allocator, ArenaAllocator and DebugAllocator pass the torture test (4026 allocs, 3963 frees, 2011 resize calls); DebugAllocator's `deinit` reports no leak |
| ch07 challenge | `challenge-sizeclass.zig`: pools for 16-256 bytes plus the free list pass the torture test (8019 allocs: 4507 from pools, 3512 from the free list), no slot live at the end |
| ch07 doc | `Allocator.resize` stays in place, `remap` may move; page allocator: 100 bytes occupy a page, `resize` to 4096 is `true`; `doc-answers.md` |
| ch08 ex1 | `hello_raw` plan: segment 0 `R` at 0x400000 (0x1fc bytes), segment 1 `R X` at 0x4011fc (0x43 bytes); under the kernel the page at 0x401000 also holds file bytes 0..0x1fb (ELF magic, checked with gdb), under `eload` zeros; `ex1-answer.md` |
| ch08 ex2 | `showstack` direct against `eload`: everything identical except the auxv type list (the kernel adds 27 and 28, `AT_RSEQ_*`); `ex2-answer.md` |
| ch08 ex3 | the 12 refusals mapped to the lines of `elf64.parse` and the messages; the 13th file (`ex3-mkmem.py`) is refused with `MemSmallerThanFile`; `ex3-answer.md` |
| ch08 ex4 | static glibc without `AT_PHNUM` faults in `_dl_allocate_tls_init`, without `AT_RANDOM` in `__libc_start_main_impl` (gdb + nm); `ex4-answer.md` |
| ch08 ex5 | without `reset_signals_like_exec` gdb warns `Found custom handler for signal ...`; with it, not; `ex5-answer.md` |
| ch08 challenge | `challenge-mmap.patch`: map the file instead of copying; `/bin/cat /proc/self/maps` shows its file name and offsets; all guests and `python3` still run |
| ch08 doc | `AT_SECURE`: `getauxval(3)` and `ld.so(8)` (secure-execution mode); `LD_SHOW_AUXV=1` shows `AT_SECURE: 0` under `eload`; `doc-answers.md` |
| ch09 ex1 | `readelf -d`: libgreet has `SONAME libgreet.so.1`, init/fini arrays, no `NEEDED`; host has four `NEEDED`, `RUNPATH $ORIGIN/../v1`, no `FLAGS`; `ex1-answer.md` |
| ch09 ex2 | `greet_version` and `getpid` are `JUMP_SLOT`, `greet_calls` is `GLOB_DAT`; `ex2-answer.md` |
| ch09 ex3 | `gotwalk` lazy: three stubs, `greet_version` resolved after its first call, `greet` after its call, `__errno_location` never; `LD_BIND_NOW=1`: all resolved at the start; `/usr/bin/ls` has `FLAGS BIND_NOW`; `ex3-answer.md` |
| ch09 ex4 | with `RUNPATH` the `LD_LIBRARY_PATH` directory wins (interface-2 library loaded); after `patchelf --force-rpath` the program's `RPATH` wins; `ex4-answer.md` |
| ch09 ex5 | `ex5-count.zig`: `LD_PRELOAD` counter: `host` counted once, `loadhost` 0 times (`dlsym` on a handle does not search the global scope) |
| ch09 challenge | `challenge-deps.zig`: direct `NEEDED` and where each is found, agrees with `ldd` on `host`, the moved copy and `/usr/bin/ls`; `challenge-notes.md` |
| ch09 doc | `LD_DEBUG` categories (`libs`, `bindings`, `statistics`); `-z now` has the same effect as `LD_BIND_NOW=1`; `doc-answers.md` |
| ch10 ex1 | two descriptors, one file: without `O_APPEND` the second writer overwrites (`BBAA`), with it each write goes to the end (`AAAABB`); `ex1_overwrite.zig` |
| ch10 ex2 | `zstat`: `TYPE MODE NLINK SIZE` without following a final link, equal to `stat -c '%F %a %h %s'`; `ex2_zstat.zig` |
| ch10 ex3 | `zdu` counts a hard-linked file once: `out/tree` is 46 bytes in 6 files; `ex3_zdu.zig` |
| ch10 ex4 | an image read by hand: `/notes` is inode 2, `/README` 3, `/notes/b.txt` 4, `/big.bin` 5 (12 direct blocks plus 28 through the indirect block); `ex4-answer.md` |
| ch10 ex5 | the largest TFS1 file is (12 + 256) x 1024 = 274432 bytes; one byte more is refused with `FileTooBig` and changes nothing; `check_ch10.py` |
| ch10 ex6 | zero the entry of `/README`: `fsck` reports the inode and its block as leaked (two messages for one lost file); `check_ch10.py` |
| ch10 challenge | `cp` inside an image (`challenge_cp.zig`): same bytes, new inode, clean fsck; a refused copy leaves the image byte-identical (the library checks before it changes anything) |
| ch10 doc | `O_CREAT` with `O_EXCL` on a dangling symbolic link fails with `EEXIST`; `d_type` may be `DT_UNKNOWN`; a directory's `st_size` is file-system specific; `doc-answers.md` |
| ch11 ex1 | partition 2 of `out/gpt.img` starts at LBA 18432 = byte 9437184 = 0x900000 and has 45056 sectors; slicing the image equals `disktool extract`; `ex1-answer.md` |
| ch11 ex2 | the protective MBR entry is `00 00 02 00 ee 14 10 04 01 00 00 00 ff ff 00 00` (type ee, first LBA 1, 65535 sectors; the last-sector CHS `14 10 04` is real for a disk this small); `ex2-answer.md` |
| ch11 ex3 | backup header at LBA 65535, backup array at 65503..65534, last usable LBA 65502, first usable 34; the two arrays are identical; `ex3-answer.md` |
| ch11 ex4 | partitions start on 1 MiB boundaries (2048 sectors) so that 4 KiB blocks, flash erase blocks and stripes stay aligned; `ex4-answer.md` |
| ch11 ex5 | `out/esp.fat` has 8143 data clusters: FAT16 by the cluster-count rule; overwriting the label with `FAT32   ` changes nothing (`fsck.fat -v` still says 16 bit entries); `ex5-answer.md` |
| ch11 ex6 | reading 1 MiB takes 2048 requests of 512 bytes or 16 of 128 KiB; `ex6_counts.zig` |
| ch11 challenge | `challenge_fallback.zig` lists the partitions from the backup GPT when the primary header or array is damaged, says which copy it used, and fails when both are damaged |
| ch11 doc | `/sys/block/X/size` is in 512-byte sectors whatever the logical sector size (equals `lsblk -b` for every device here); `doc-answers.md` |
| ch12 ex1 | `null` 1:3, `zero` 1:5, `full` 1:7, `random` 1:8, `urandom` 1:9; `/proc/devices` says major 1 is `mem` (also `5 /dev/tty`, `136 pts`); `ex1-answer.md` |
| ch12 ex2 | a write to `/dev/full` is reported (`write failed: ENOSPC` on stderr, exit 1) and the same program succeeds on `/dev/null`; `ex2_diskfull.zig` |
| ch12 ex3 | a pty window set to 30x100 on the master reads back as `30x100` on the slave; `ex3_ptywin.zig` |
| ch12 ex4 | fixture block sizes: `nvme0n1 512 512`, `sr0 2048 2048`, `vda 512 4096` (a 4096-byte physical sector emulating 512-byte logical ones); `ex4_blocksize.zig` |
| ch12 ex5 | for files you own the owner bits alone decide: 000 no/no, 200 no/yes, 400 yes/no, 600 yes/yes, 040 no/no, 004 no/no; `devperm` and the kernel agree; `ex5-answer.md` |
| ch12 ex6 | kernel and udev agree on MAJOR, MINOR, DEVTYPE; udev's DEVNAME is `/dev/` plus the kernel's and udev adds properties only it knows; `ex6-answer.md` |
| ch12 challenge | `devwatch` polls `ROOT/sys/block` and prints `added NAME` / `removed NAME`; tested by changing a copy of the fixture while it runs; `challenge_devwatch.zig` |
| ch12 doc | `null(4)`/`full(4)` sentences, `/proc/devices` format, `sysfs-block` size unit; `doc-answers.md` |
| ch13 ex1 | `192.168.1.20:8080` is `02 00 1f 90 c0 a8 01 14` + 8 zero bytes; `addr` prints it ([`ex1-answer.md`](ch13/ex1-answer.md)) |
| ch13 ex2 | UDP echo server and client (`udp_echo.zig`): three datagrams, three echoes, boundaries kept ([`ex2-answer.md`](ch13/ex2-answer.md)) |
| ch13 ex3 | raw DNS response hexdump (`ex3_dns_hex.py`): ttl `00 00 01 2c` = 300 at offset 0x29, address `0a 01 02 04` at 0x2f, pointer `c0 0c` ([`ex3-answer.md`](ch13/ex3-answer.md)) |
| ch13 ex4 | `fill.zig`: `send` returns EAGAIN after about 2.6 MB on one run (not a constant) ([`ex4-answer.md`](ch13/ex4-answer.md)) |
| ch13 ex5 | the `R` (reverse) command for `framed` as `ex5-reverse.patch`; `znet frame ... R abc` gives `cba` ([`ex5-answer.md`](ch13/ex5-answer.md)) |
| ch13 challenge | `relay.zig`: epoll TCP forwarder with per-direction back-pressure and half-close; 3,000,000 bytes, 0 mismatches ([`challenge-relay.md`](ch13/challenge-relay.md)) |
| ch13 doc | `man 2 recv` MSG_TRUNC returns the real datagram length: 6 for a 6-byte datagram in a 1-byte buffer ([`doc-answers.md`](ch13/doc-answers.md)) |
| ch14 ex1 | `fcntl(F_SETPIPE_SZ)` to 1 MiB, filled with non-blocking writes: default 65536, now 1048576 (limit: `/proc/sys/fs/pipe-max-size`) ([`ex1-answer.md`](ch14/ex1-answer.md)) |
| ch14 ex2 | `pipeline printf ... -- sort -- uniq -c` gives `1 a` `2 b`; without the parent's closes (`ex2-leaky.patch`) it hangs (timeout 124): EOF needs every write end closed ([`ex2-answer.md`](ch14/ex2-answer.md)) |
| ch14 ex3 | descriptor passed between two unrelated programs over a named UNIX socket (`ex3_send.zig`, `ex3_recv.zig`) ([`ex3-answer.md`](ch14/ex3-answer.md)) |
| ch14 ex4 | a default POSIX message queue accepts `msg_max` (10) messages, then EAGAIN (`ex4_mqfull.zig`) ([`ex4-answer.md`](ch14/ex4-answer.md)) |
| ch14 ex5 | self-pipe trick: the handler writes one byte, the main loop prints (`ex5_selfpipe.zig`) ([`ex5-answer.md`](ch14/ex5-answer.md)) |
| ch14 challenge | SPSC ring in shared memory, 1024 slots, futex sleep/wake with a lost-wake-up-free protocol: 2,000,000 values, sum matches (`ring.zig`) ([`challenge-ring.md`](ch14/challenge-ring.md)) |
| ch14 doc | `man 7 pipe`: writes of at most PIPE_BUF (4096) are atomic: 4000 records, 0 mixed (`doc_atomic.zig`) ([`doc-answers.md`](ch14/doc-answers.md)) |
| ch15 ex1 | `ex1_childstat`: wait status decoded: `exited with status 7` vs `killed by signal 9` (a shell shows 137) ([`ex1-answer.md`](ch15/ex1-answer.md)) |
| ch15 ex2 | a service's helper (`forker.sh` starts `sleep 31337`) survives `stop`; `ex2-group.patch` signals the process group (`kill(-pid)`) and it does not ([`ex2-answer.md`](ch15/ex2-answer.md)) |
| ch15 ex3 | reload changes `stop_timeout_ms` without restarting (same pid); the new timeout applies to the next stop ([`ex3-answer.md`](ch15/ex3-answer.md)) |
| ch15 ex4 | `max_restarts = 0` with `on-failure`: one start, `giving up: 0 restarts within 10000 ms`, state failed ([`ex4-answer.md`](ch15/ex4-answer.md)) |
| ch15 ex5 | `ex5_zombie`: state `Z` in `/proc` before `wait4`, gone after ([`ex5-answer.md`](ch15/ex5-answer.md)) |
| ch15 challenge | log rotation: `challenge-rotate.patch` adds `zsupctl rotate` (reopen the log path); verified after `mv` ([`challenge-rotate.md`](ch15/challenge-rotate.md)) |
| ch15 doc | `man 2 pidfd_open`: readable only after the process exits (and until reaped); `pidfd_send_signal` after reaping gives ESRCH (`doc_pidfd.zig`) ([`doc-answers.md`](ch15/doc-answers.md)) |
| ch16 ex1 | reset state `rip=0xfff0`, `cs=0xf000` (hidden base `0xffff0000`): first instruction at `0xfffffff0` is `ea 5b e0 00 f0` = `jmp 0xf000:0xe05b` (linear `0xfe05b`) ([`ex1-answer.md`](ch16/ex1-answer.md)) |
| ch16 ex2 | at `hbreak *0x7c00`: `cs=0`, `dl=0x80` (boot drive), the sector's own bytes at `0x7c00`, `55 aa` at `0x7dfe` ([`ex2-answer.md`](ch16/ex2-answer.md)) |
| ch16 ex3 | no `55 AA`: SeaBIOS prints `No bootable device.`, never `Booting from 0000:7c00`; the machine never exits by itself ([`ex3-answer.md`](ch16/ex3-answer.md)) |
| ch16 ex4 | `diskinfo` agrees with `sfdisk -d` on a three-partition MBR (type 0x82, one bootable, disk id 0badc0de) ([`ex4-answer.md`](ch16/ex4-answer.md)) |
| ch16 ex5 | `isProtective`: signature, exactly one entry, type 0xEE; 4 unit tests (`ex5_test.zig`) ([`ex5-answer.md`](ch16/ex5-answer.md)) |
| ch16 ex6 | the initramfs is one `cpio` newc archive with one file, `init` (size of `zig-out/bin/init`) ([`ex6-answer.md`](ch16/ex6-answer.md)) |
| ch16 challenge | `mystery.img`: protective-MBR GPT (ESP + root) whose first 440 bytes are boot code: bootable by BIOS (prints a line) and UEFI ([`challenge-answer.md`](ch16/challenge-answer.md)) |
| ch16 doc | SDM Table 12-1 (PDF page 3522): `EIP=0000FFF0H`, `CS` selector `F000H`, base `FFFF0000H`; UEFI 2.11 Table 3.4 (page 169): fallback file names ([`doc-answers.md`](ch16/doc-answers.md)) |
| ch17 ex1 | layout: stage 1 = 512 bytes ending `55 AA`; kernel ELF magic at LBA 65 (byte 33280); command line in LBA 257; loader at byte `0x1000` of its area (`entry.bin` = 294 bytes) ([`ex1-answer.md`](ch17/ex1-answer.md)) |
| ch17 ex2 | corrupt ELF magic: `loader: the kernel file is not an ELF file`; `e_machine` = ARM: `loader: the kernel is not for x86-64`; both exit code `0x7E` ([`ex2-answer.md`](ch17/ex2-answer.md)) |
| ch17 ex3 | `verbose` flag kernel (`ex3_kernel.zig`, built with `-Dkernel=`): 7 table lines only with the flag ([`ex3-answer.md`](ch17/ex3-answer.md)) |
| ch17 ex4 | `segmentOk(paddr, memsz)`: in `[1 MiB, 1 GiB)`, no wrap-around; 3 unit tests (`ex4_elfcheck.zig`) ([`ex4-answer.md`](ch17/ex4-answer.md)) |
| ch17 ex5 | gdb at `kmain`: `BootInfo` = magic `0x544f4f424f464641`, `mmap_count` 7, `mmap` 0x6010, `cmdline` 0x7000, kernel 0x100000..0x103330 ([`ex5-answer.md`](ch17/ex5-answer.md)) |
| ch17 challenge | `memsum` kernel (`challenge_memsum.zig`): usable ranges, KiB per type, highest usable address; matches the chapter kernel's table and SeaBIOS's log ([`challenge-answer.md`](ch17/challenge-answer.md)) |
| ch17 doc | Intel SDM §12.8.5 (PDF page 3531): the five steps of entering IA-32e mode in order = `entry.s`; UEFI 2.11 `GetMemoryMap` (page 244) / `ExitBootServices` (page 288): the MapKey ([`doc-answers.md`](ch17/doc-answers.md)) |
| ch18 ex1 | gate 14 read from gdb: selector 8, type 0xE, present, DPL 0, IST 0; its stub starts `push 0xe` (no placeholder), vector 0's pushes `0` twice ([`ex1-answer.md`](ch18/ex1-answer.md)) |
| ch18 ex2 | write to unmapped `0x40000000`: error code 2 (bit 1 = write), cr2 `40000000` (`ex23_kernel.zig`, scenario `pfw`) ([`ex2-ex3-answer.md`](ch18/ex2-ex3-answer.md)) |
| ch18 ex3 | divide handler adds 2 to the saved `rip` (`divl %ecx` = `f7 f1`); the program survives with eax=1 (`div0skip`) ([`ex2-ex3-answer.md`](ch18/ex2-ex3-answer.md)) |
| ch18 ex4 | divisors 11931 (100.0069 Hz), 1193 (1000.1526 Hz), 66287 for 18 Hz does not fit 16 bits ([`ex4-ex5-answer.md`](ch18/ex4-ex5-answer.md)) |
| ch18 ex5 | every `sti` in the kernel is followed by `hlt` (`objdump`); the race if they were apart ([`ex4-ex5-answer.md`](ch18/ex4-ex5-answer.md)) |
| ch18 challenge | keyboard kernel (`challenge_keys.zig`, IRQ 1, port 0x60): `sendkey a` through the QEMU monitor gives scancodes `0x1e` and `0x9e` (`keys.py`) ([`challenge-answer.md`](ch18/challenge-answer.md)) |
| ch18 doc | SDM Table 7-1 (pages 3352-3353): error codes for vectors 8, 10-14, 17, 21; the kernel also lists AMD's 29 and 30 ([`doc-answers.md`](ch18/doc-answers.md)) |
| ch18 broken | `zig build -Dforget_addrsp`: `iretq` pops the vector and error code as `rip`/`cs`: #GP at `isr_common+55`; found with `-d int` and `objdump` ([`broken-answer.md`](ch18/broken-answer.md)) |
| ch19 ex1 | `pcilist` (sysfs, ordinary user) lists the same devices as `lspci -n -D`; `check_ch19.py` compares them |
| ch19 ex2 | `ioprobe`: `ioperm` and `iopl` give `EPERM`, `/dev/mem` and `/dev/port` give `EACCES`, sysfs gives the 64-byte header only; [`ex2-answer.md`](ch19/ex2-answer.md) |
| ch19 ex3 | guest `ex3_fwcfg.zig`: fw_cfg item 1 reads `00000003` (traditional interface + DMA) |
| ch19 ex4 | three BARs by hand: I/O 256 bytes at `0xC000`; 64-bit prefetchable 1 MiB; 32-bit 16 KiB; `ex4_bar_test.zig`, [`ex4-answer.md`](ch19/ex4-answer.md) |
| ch19 ex5 | guest `ex5_dmalimit.zig`: EDU DMA of 64 and 4096 bytes is intact, 4097 and 5000 are silently refused; [`ex5-answer.md`](ch19/ex5-answer.md) |
| ch19 ex6 | `ex6_volatile.zig`: `wait_plain` loads once and spins on a jump; `wait_volatile` and `wait_atomic` load on every pass |
| ch19 challenge | three unknown devices (`pvpanic-pci` 1b36:0011, `pci-serial` 1b36:0002, `ne2k_pci` 10ec:8029) identified from ids, classes and BAR shapes; [`challenge-report.md`](ch19/challenge-report.md) |
| ch19 doc | `PCI_COMMAND_MASTER` is `0x4` (`/usr/include/linux/pci_regs.h`); DMA fails at command `0x0103` and works at `0x0107`; [`doc-answers.md`](ch19/doc-answers.md) |
| ch20 ex1 | RISC-V: `counter` 4 bytes in `.data`, `table` 64 + `pool_memory` 256 = 320 in `.bss`, the stack in no section; AVR: `.data` 23 bytes (both strings), `.bss` 1; [`ex1-answer.md`](ch20/ex1-answer.md) |
| ch20 ex2 | with the `.bss` loop 16 of 16 words are zero, without it 0 of 16 (RAM pre-filled with 0xA5); [`ex2-answer.md`](ch20/ex2-answer.md) |
| ch20 ex3 | `ex3_spi_mode3.zig`: SPI mode 3 driver (clock idles high, falls first), host test with a pin recorder |
| ch20 ex4 | `ex4_blink.zig`: LED 250 ms on, 750 ms off twice; simavr shows on at 0.003 ms and 1000.004 ms, off at 250.004 ms |
| ch20 ex5 | `ex5_pool_test.zig`: 10 words + 100 bytes use 140 of 256; 101 bytes + 10 words use 144 (padding); [`ex5-answer.md` not needed: the test is the answer] |
| ch20 ex6 | `ex6_debug.sh`: lldb at `main` of the control firmware reads `0xa5a5a5a5 0xa5a5a5a5` from `fw_rv.table`; [`ex6-answer.md`](ch20/ex6-answer.md) |
| ch20 challenge | `challenge_thermo.zig`: `readTemperature` over I2C: `0x1910` = 401, `0xFA80` = -88 (sixteenths of a degree), missing sensor = `error.NoDevice`; [`challenge-notes.md`](ch20/challenge-notes.md) |
| ch20 doc | ATmega328P data sheet: `UBRRn = fOSC/(16 BAUD) - 1`; 103 and 51 give 9600 and 19200 baud; the 19200 build's line takes 5.734 ms against 11.456 ms (ratio 1.998); [`doc-answers.md`](ch20/doc-answers.md) |
| ch21 ex1 | `strace -e trace=read`: `zu head -n 3` makes one 65536-byte read; `cat` and `tail` read the whole file (36 reads for a 2,288,890-byte file: 35 data reads and the 0-byte read); `ex1-answer.md` |
| ch21 ex2 | the exit-status table: 0 success, 1 failure, 2 usage error/trouble in `grep` and `sort`; same for GNU and zu on 15 commands; `ex2-answer.md` |
| ch21 ex3 | `cat -v` (^X, ^?, M- notation), `-A` = `-vET`; `ex3/cat.zig` matches GNU on 36 invocations |
| ch21 ex4 | `wc -m -c utf8.txt`: 31 bytes, 22 characters; zu and GNU agree under `LC_ALL=C` and `LC_ALL=C.UTF-8`; checked in `check_ch21.py` |
| ch21 ex5 | without `sys.defaultSigpipe()`, `zu cat /dev/zero | head -c 1` gives `cat: write error: Broken pipe` and status 1 instead of death by SIGPIPE; `ex5/zu.zig` |
| ch21 challenge | `zu nl` (`-b -n -w -s -v -i`): `challenge/nl.zig` matches GNU nl on 90 invocations |
| ch21 doc | `wc -L` counts a tab as advancing to the next multiple of 8; `doc-answer.md` |
| ch22 ex1 | `echo hi | tr a-z A-Z > /dev/null`: 2 forks, 1 `pipe2` (O_CLOEXEC), 3 `dup2`, 2 successful `execve` (the shell, `/usr/bin/tr`; `echo` is a builtin) and one failed `execve` per PATH directory before `/usr/bin`; `check_ch22.py` |
| ch22 ex2 | twelve quoting/splitting/globbing/substitution scripts give the same output under dash and zish; `ex2-answer.md` |
| ch22 ex3 | `${v#pat} ${v##pat} ${v%pat} ${v%%pat}` implemented with `fnmatch`; `ex3/expand.zig` agrees with dash on 10 cases |
| ch22 ex4 | without the SIGPIPE reset `while true; do echo y; done \| head -n 1` never ends (the builtin in a forked child only sees EPIPE); checked by building the edited shell |
| ch22 ex5 | on a pty, while `sleep 3` runs its group is the terminal's foreground group (`pgid == tpgid`, STAT has `+`), the shell's is not; `ex5_tpgid.py` |
| ch22 challenge | `case ... esac` (token `;;`, grammar, node, `fnmatch` with quoted flags); `challenge/apply_case.py` edits a copy of the sources; matches dash on 19 cases |
| ch22 doc | `"$@"` is one field per parameter (none when there are none), `"$*"` one field joined by the first IFS character; `doc-answer.md` |
| ch23 ex1 | the one extra export without the version script is `tab_debug_dump`; with `local: *;` it is hidden (11 names against 10); `ex1-answer.md` |
| ch23 ex2 | `ex2-wordcount.c`: counts words with libtab 1.0 (counts stored as decimal strings, borrowed pointer used before the next `tab_put`); agrees with `sort \| uniq -c` |
| ch23 ex3 | `ex3-borrowed.c` (stale pointer after `tab_put` replaced the value) is reported by AddressSanitizer as heap-use-after-free; `ex3-fixed.c` looks the key up again |
| ch23 ex4 | the 4 x 4 table (built against / run with): 1.0 and 1.1 rows `ok ok wrong refused`, 1.2 row `wrong wrong ok refused`, 2.0 row refused except 2.0; `abicheck.py` exit codes 0, 1, 0; `ex4-pairs.c`, `ex4-answer.md` |
| ch23 ex5 | a struct `{u64, f64}` is returned in `rax` and `xmm0` (INTEGER then SSE eightbytes); `ex5-callconv.zig`, `ex5-answer.md` |
| ch23 ex6 | ctypes `Stats` with 32-bit fields against 1.2 corrupts the next word (guard becomes 8, bytes 0); with 64-bit fields against 1.1 it misreads (entries 34359738369); `ex6-ctypes.py`, `ex6-answer.md` |
| ch23 challenge | libtab 1.3 with `tab_clear` in a new node `TAB_1.3`: `challenge-1.3.patch` (for `src/tab.zig`), `challenge/include/tab.h`, `challenge/tab-1.3.map`; `abicheck.py` says compatible, the 1.0 program still runs, a program using `tab_clear` is refused by 1.1 with `version TAB_1.3 not found`; `challenge-notes.md` |
| ch23 doc | GNU ld manual 3.9 `VERSION`: `local: *;` and `NODE { ... } PARENT;`; `readelf -V`: Zig's lld writes `Cnt: 1` for a node with a parent, GNU ld 2.46 writes `Cnt: 2` and `Parent 1: TAB_1.0`; `doc-answers.md` |
| ch24 ex1 | only the dynamic C program and the `link_libc` Zig program have an interpreter and `libc.so.6`; only the dynamic C program calls `openat` before main; `hello_rt` makes exactly 3 system calls (execve, write, exit_group); `ex1-answer.md` |
| ch24 ex2 | `ex2-revecho.zig` on `rt.zig`: arguments in reverse order, exit status = argc |
| ch24 ex3 | `rt_tls_off` dies with SIGSEGV on an `%fs:` access with `fs_base = 0`; `rt_tls` has a non-zero `fs_base`; the `align(16)` finding; `ex3-answer.md` |
| ch24 ex4 | `ex4-exit.zig`: handlers run last-in first-out, after main and before the flush; a panic skips them (status 101); `rt.exit(42)` runs them |
| ch24 ex5 | `ex5-green.zig`: 3 green threads with 1, 3, 2 steps; the output equals a model of the round robin (`T1 1/1`, `T2 1/3`, `T3 1/2`, `T2 2/3`, `T3 2/2`, `T2 3/3`) |
| ch24 ex6 | `ex6-reverse.mu` prints 5 4 3 2 1 on both runtimes with threshold 3 (2 collections, 10 pairs allocated) and agrees with `mu_ref.py` |
| ch24 challenge | the `len` instruction: `challenge-len.patch` for `src/vm.zig` (opcode, case, unit test); 8 tests pass; `challenge-notes.md` |
| ch24 doc | psABI 3.4.1: at `_start` `rsp` is 16-byte aligned, `*rsp = argc`, `rdx = 0`; `doc-answers.md` |
| ch25 ex1 | `1 + 2 * 3 - 4 < 5 && !0` parses to `(and (lt (sub (add 1 (mul 2 3)) 4) 5) (not 0))` (`zc --ast`) and prints 1; `ex1-answer.md` |
| ch25 ex2 | `-O` takes `tl/fold.tl` from 53 to 21 instructions and `tl/fib.tl` from 85 to 81 (the unreachable `push 0; ret`); `ex2-answer.md` |
| ch25 ex3 | `gcd` by Euclid: gcd(1071, 462) = 21, gcd(17, 5) = 1, gcd(0, 9) = 9; `ex3_gcd.tl` |
| ch25 ex4 | the call in `print(7);` is `e8 00 00 00 00` with `R_X86_64_PLT32 zc_print-0x4` before linking and `e8 09 00 00 00` after (0x40101c - 0x401013 = 9); `ex4-answer.md` |
| ch25 ex5 | archive first links only because the entry symbol `_start` pulls `rt.o` in; with `-e zc_main` the archive must come last (``undefined reference to `zc_print'`` otherwise); `ex5-answer.md` |
| ch25 ex6 | `zig cc -target riscv64-linux-musl / aarch64-linux-musl / x86_64-windows-gnu` give RISC-V, AArch64 and PE32+ AMD64 files (headers read; none run); `ex6-answer.md` |
| ch25 challenge | `challenge_rt_hex.zig`: a runtime whose `zc_print` writes `0xff`, `0xffffffffffffffff`, `0x0`; linked against the unchanged compiler output |
| ch25 doc | `ld --gc-sections` removes `unused_fn` only when the C file is compiled with `-ffunction-sections`; `doc-answers.md` |
| ch26 ex1 | `bugs-{safe,fast} oob 7` print `admin = 0` (index 7 is inside `name`); index 8 panics in the checked builds and sets `admin = 1` in ReleaseFast; `ex1-answer.md` |
| ch26 ex2 | `hcheck` agrees with `readelf` (PIE, NX, RELRO, canary) on the first twenty ELF programs of `/usr/bin`; `readelf` needs `-W` or it shortens symbol names to `[...]`; `ex2-answer.md` |
| ch26 ex3 | `aslr-pie` moves all four addresses on every run and none under `setarch -R`; non-PIE `aslr` moves only the stack and the mapping; `ex3-answer.md` |
| ch26 ex4 | allowing `getpid` makes the filter 11 instructions instead of 9 and `getpid()` returns a pid; `ex4.patch`, `ex4-answer.md` |
| ch26 ex5 | a symlink to a file inside `pub` is served by naive and safe; one to `/etc/hostname` only by naive (`XDEV` for safe); `ex5-answer.md` |
| ch26 ex6 | `0101` crashes version 1 (all 257 inputs of 0 or 1 byte do not), version 2 says `Truncated`; `ex6-answer.md` |
| ch26 challenge | `challenge_privsep.zig`: parent and sandboxed child (read, write, exit_group) over pipes; `notes: 2`, `rejected: Truncated`, and `--misbehave` is killed by SIGSYS while the parent survives |
| ch26 doc | `PR_SET_NO_NEW_PRIVS`: set works, clearing gives `INVAL`, the exec'd `grep` reports `NoNewPrivs: 1`; `doc_nnp.zig`, `doc-answers.md` |
| ch27 ex1 | all 12 members of `sys.Error` classified with a `switch` that has no `else`; a copy without the `NoSpace` prong does not compile and the message names `NoSpace`; `ex1_classify.zig`, `ex1_missing.zig` |
| ch27 ex2 | `defer`/`errdefer` order: n=0 `block d, end of f, d2, d1`; n=1 `block e, block d, e1, d1`; n=2 `block d, e2, d2, e1, d1`; `ex2_order.zig` |
| ch27 ex3 | 3,000,000 bytes through a slow NON-BLOCKING pipe arrive intact with `writeAllPatient` (poll on `WouldBlock`); the naive copier (one `write` per `read`) loses data or fails; `ex3_copy.zig` |
| ch27 ex4 | atomic replace: `open tmp, write, fsync, rename, open directory, fsync` in that order (checked from `strace`); `ex4_atomic.zig` |
| ch27 ex5 | "equal jitter": ceilings 50, 100, 200, 400, 400, 400, 400 ms and every one of 1,000 draws per attempt in [ceiling/2, ceiling]; `ex5_backoff.zig` |
| ch27 ex6 | `Store.open` + `put` + `del` pass `checkAllAllocationFailures`; removing one `deinit` is caught as a leak; `ex6_oom_test.zig` |
| ch27 challenge | crash-safe compaction: new file, fsync, rename, fsync directory; stopped at `mid-write`, `before-rename`, `after-rename` the data is unchanged, and the next run removes the leftover `.new`; `challenge_compact.zig` |
| ch27 doc | `PIPE_BUF` = 4096 (`getconf`), writes up to it are atomic (all or `EAGAIN`), larger writes may be cut short, default capacity 65,536 bytes; `doc-answers.md` |
| ch28 ex1 | honest benchmark of `std.mem.sort` (200,000 `u32`): min/median/max, the copy subtracted, result checked sorted, min <= median <= max; `ex1_bench.zig` |
| ch28 ex2 | `Record` is 48 bytes; summing one field of 4,000,000 records streams 192,000,000 bytes = 3,000,000 cache lines (AoS) against 32,000,000 bytes = 500,000 lines (SoA); SoA >= 1.5x faster (at 1,000,000 records it was NOT on this machine: the data fits in the 32 MiB L3); `ex2_layout.zig` |
| ch28 ex3 | 256-byte entity, 16-byte hot part: 16x fewer bytes per step, and the split version is >= 2x faster; `ex3_hotcold.zig` |
| ch28 ex4 | 10,000 allocations of 16 bytes: 10,000 `mmap` with `page_allocator`, fewer than 30 with an arena, 0 with a fixed buffer (strace between BEGIN/END markers); `ex4_arena.zig` |
| ch28 ex5 | `write` calls = ceil(100000 / (size // 10)) for buffer sizes 1, 10, 100, 1000, 4096, 65536 (100000 ... 16), matching strace; `ex5_batch.zig` |
| ch28 ex6 | the SIGPROF sampler names `transform` (work 14 : 3 : 3) as the hot function with more than half of the samples; `ex6_mystery.zig` |
| ch28 challenge | word frequencies: `challenge_slow.zig` (per-word allocation, linear search) against `challenge_fast.zig` (hash map, no copies, table pre-sized): same output as Python's `Counter`, at least 3x faster; |
| ch28 doc | `CLOCK_MONOTONIC` (resolution 1 ns here, never goes backwards in 1,000,000 reads) vs `CLOCK_REALTIME` (can jump), `man 2 clock_gettime` says MONOTONIC is affected by frequency adjustments; `doc-answers.md`, `doc_clock.zig` |
| ch29 ex1 | `./run_fault.sh debug overflow`: panic `integer overflow` at `fault.zig:13:14` in `add_one` (`return x + 1;`), called from `main` line 45; `arg + 248` = 255 as a `u8` + 1 (`ex1-answer.md`) |
| ch29 ex2 | `./variants.sh`: divzero is ABRT in Debug and ReleaseSafe and **FPE** (the CPU) in ReleaseFast; unwrap and index end with exit 0 in ReleaseFast (undefined behaviour); segv is ABRT in the safe modes, SEGV in ReleaseFast (`ex2-answer.md`) |
| ch29 ex3 | `./core.sh`: `gcore` of `stall block`; the core shows `os.linux.x86_64.syscall3` <- `os.linux.read` <- `stall.main`; file descriptors are not in a core (`ex3-answer.md`) |
| ch29 ex4 | `./run_fault.sh debug leak`: the leak report's first frame is the allocation, `fault.zig:76:28 in main` (`a.alloc(u8, 100)`); `deinit()` returns `.leak` (`ex4-answer.md`) |
| ch29 ex5 | `BUG_AT=5 ./bisect_demo.sh`: first bad commit `step 05: write the README` after 4 tests; `BUG_AT=12`: `step 12: bump the version` after 3 (`ex5-answer.md`) |
| ch29 ex6 | `python3 -I ddmin.py big_input.txt`: 258 bytes shrink to the 2 bytes `%7` in 12 test runs; `crashy` does not check that the digit after `%` is below 4 (`ex6-answer.md`) |
| ch29 challenge | `hang`: two threads asleep (`FUTEX_WAIT 1` in `Thread.join`, `FUTEX_WAIT_PRIVATE 0` in `hang.worker`); in the worker `seen` = 3 and `sum` = 60: it waits for a 4th job the producer never sends; `challenge-diagnosis.md`, `challenge-fixed.zig` |
| ch29 doc | `man 7 signal`: SEGV and ABRT default to Core, TERM to Term; ReleaseFast `stall` ends with 139/134/143, the Debug one with **134** for SEGV (Zig's handler aborts); `doc-answer.md` |
| ch30 ex1 | `tools/doccov.py versions/v1.0.0/tally.zig`: 8 of 9 documented, `total_of` missing; with the comment of `ex1-answer.md` it is 100% |
| ch30 ex2 | `apidiff.py src versions/v1.1.1-bad`: `add` changed and `tally_count_ex` removed, needs major, released as patch; `v1.0.0` -> `v1.1.0-wrong`: `TallyCounts` grew with nothing removed, needs major, released as minor (`ex2-answer.md`) |
| ch30 ex3 | `synccheck.py` rejects a renamed config key, a documented option the tool lacks, and a wrong exit status in a private copy of `man/` (the control found a real gap in the first version of the checker) |
| ch30 ex4 | ADR 0004 "Unknown configuration keys are errors" (`ex4-0004-unknown-config-keys-are-errors.md`): rejected until it is in the index, then 4 records, 0 problems; a numbering gap is rejected |
| ch30 ex5 | an example calling a function that does not exist fails `examples.py` (`FAILED`, status 1); the corrected one passes; the user guide's 3 examples pass |
| ch30 ex6 | release 1.1.1 by hand in a private copy (version in `tally.zig`, both man pages, changelog): `synccheck.py` ok and `apidiff.py` says a patch is enough; forgetting the man pages is caught (`FAIL  version`) |
| ch30 challenge | `challenge-ringbuf.zig` 10 of 10 documented (the original 0%), `challenge-guide.md` examples compile and pass (`examples.py --module ring=...`), `challenge-adr-0001.md` passes `adrcheck.py` |
| ch30 doc | `man 7 man-pages` section order: tally.1's NAME, SYNOPSIS, DESCRIPTION, OPTIONS, EXIT STATUS, FILES, EXAMPLES, SEE ALSO are in that order; swapping two is not (`doc-answer.md`) |
| ch31 ex1 | `zcat` makes 17 reads of 64 KiB (the last returns 0) and 16 writes for a 1,048,572-byte file, 26 writes with `-n`; GNU `cat` reads 256 KiB at a time (`ex1_reads.py`, `ex1-answer.md`) |
| ch31 ex2 | the suite rejects `broken/zwc` with exactly one of its 24 cases (`zwc ws`); a tab-on-stdin case separates it from reference and coreutils (`ex2_case.py`, `ex2-answer.md`) |
| ch31 ex3 | GNU `wc` also treats byte 160 (0xA0) as white space in the C locale; the specification keeps the six `isspace` bytes (`ex3_whitespace.py`, `ex3-answer.md`) |
| ch31 ex4 | GNU `head` accepts negative counts, and continues a seekable standard input for a second `-`: both unspecified for `zhead` (`ex4_gnu_head.sh`, `ex4-answer.md`) |
| ch31 challenge | `zuniq` (`-c -d -i`): model, 21 fixed and random cases, Zig implementation, GNU `uniq` wrapper; 300 random cases agree (`solutions/ch31/`, `challenge-zuniq.md`) |
| ch31 doc | `getopt(3)`: option permutation unless `POSIXLY_CORRECT`; GNU `cat FILE -n` numbers, `POSIXLY_CORRECT=1 cat FILE -n` treats `-n` as a file; `zcat` always permutes (`doc_getopt.sh`, `doc-answers.md`) |
| ch32 ex1 | backoff 30 ms doubling, capped at 100: delays 30, 60, 100, 100, then `giving up: 4 restarts within 10000 ms` (`ex1_backoff.py`, `ex1-answer.md`) |
| ch32 ex2 | three SIGKILLs at once are all reported: one SIGCHLD can stand for several children, so `wait4(-1, WNOHANG)` loops (`ex2_burst.py`, `ex2-answer.md`) |
| ch32 ex3 | Chapter 15's `zsup` hangs at SIGTERM while a restart is pending (the loop waits for an event that cannot come); `zsup-shutdown-fix.patch` (18 changed lines) fixes it; the reference had the same bug first (`ex3_shutdown_bug.py`, `ex3-answer.md`) |
| ch32 ex4 | one service death costs two `wait4` calls: the first returns the pid, the second `ECHILD` (`ex4_strace.py`, `ex4-answer.md`) |
| ch32 challenge | log reopening on SIGUSR1: `challenge-usr1.patch` (18 changed lines), a new scenario the unpatched supervisor fails and the patched one passes with all 17 old ones (`challenge_accept.py`, `challenge-usr1.md`) |
| ch32 doc | `signal(7)`: the mask survives `fork` and `execve`; `/proc/PID/status` `SigBlk` is 0 for the reference's `sleep` and `0x14003` (HUP, INT, TERM, CHLD) for the build without the reset (`doc_sigmask.sh`, `doc-answers.md`) |
| ch33 ex1 | `fat16.img`: 512-byte sectors, 4 per cluster, 4 reserved, 2 FATs of 64 sectors, 512 root entries, 65,536 sectors (the 16-bit total is 0: the 32-bit field is used), 16,343 data clusters, therefore FAT16; the type string at offset 54 is not used; equals `fsck.fat -n -v` and `imgtool identify` (`ex1_bpb.py`, `ex1-answer.md`) |
| ch33 ex2 | `/big.bin` of `fat32.img`: 150,000 bytes in 293 clusters starting at 25, 293 fragments (every second cluster); reassembled through the FAT it equals the file (`ex2_chain.py`, `ex2-answer.md`) |
| ch33 ex3 | "Long File Name.txt": 2 long-name entries (orders 0x42 then 0x01) before the short entry `LONGFI~1TXT`; its checksum 212 is stored in both (`ex3_lfn.py`, `ex3-answer.md`) |
| ch33 ex4 | the deleted entry in `/docs`: first byte 0xE5, alias `LDNOT~1.TXT`, 22 bytes, first cluster 13; content readable from the data area, the FAT no longer links it (`ex4_deleted.py`, `ex4-answer.md`) |
| ch33 challenge | `imgtool stat`: `challenge-stat.patch` adds type, size, first cluster, clusters, fragments; 44 new cases (expected from the fixture builder's chain record) fail on the unpatched reference and pass patched, with all 154 old ones (`challenge_accept.py`, `challenge-stat.md`) |
| ch33 doc | UEFI 2.11 13.3.1.2: 8.3 names stored upper case, LFN case-sensitive, uniqueness case-insensitive, shown on `fat16.img`; the same text defers FAT12/16/32 selection to the FAT specification (not cached); `mkfs.fat -F 16` refuses too few clusters (`doc_names.py`, `doc-answers.md`) |
| ch34 ex1 | `--explain`: `hello` is ET_EXEC with 2 segments (entry `0x4011dc`), `pie_rel_pie` is ET_DYN with 3 segments and 3 RELATIVE relocations, `/bin/true` is refused with `E_INTERP` ([`ex1-answer.md`](ch34/ex1-answer.md)) |
| ch34 ex2 | five refusals matched to the field `readelf` shows: `RWE` flags (`E_WX`), `INTERP` (`E_INTERP`), `TLS` (`E_TLS`), offset/address mismatch mod 0x1000 (`E_SEGALIGN`), `Type: REL` (`E_TYPE`) ([`ex2-answer.md`](ch34/ex2-answer.md)) |
| ch34 ex3 | the child's order from `strace -f`: fork, limits (4 `prlimit64`), map + protect segments, stack, `getrandom`, `prctl(NO_NEW_PRIVS)`, `seccomp`, then the guest's `write` ([`ex3-answer.md`](ch34/ex3-answer.md)) |
| ch34 ex4 | the 14-instruction filter evaluated by hand and by a Python interpreter over `--dump-policy`: read/write(1,2)/exit_group allow; write(5), getpid, another architecture kill ([`ex4-answer.md`](ch34/ex4-answer.md)) |
| ch34 ex5 | `hog` is refused for `--mem` 64, 128, 256 and 512 and not for 1024: the limit counts all mapped address space ([`ex5-answer.md`](ch34/ex5-answer.md)) |
| ch34 challenge | RELRO (`challenge.patch`): `relro_pie` writes into its constant table under the reference loader and is killed with SIGSEGV under the patched one; still accepted ([`challenge-answer.md`](ch34/challenge-answer.md)) |
| ch34 doc | `seccomp(2)`: without `no_new_privs` the call fails with EACCES (errno 13), with it it succeeds; `doc_experiment.py` ([`doc-answer.md`](ch34/doc-answer.md)) |
| ch35 ex1 | QEMU's `-d int` log has exactly two exceptions: `v=00 e=0000 IP=0008:...100804` (divide error: the same eip the kernel printed) and `v=0e e=0002 CR2=...800000` (page fault, error code 2) ([`ex1-answer.md`](ch35/ex1-answer.md)) |
| ch35 ex2 | gdb on `qemu-system-i386`'s stub (port 18651): at `_start` `eax` = `0x2badb002`, `ebx` points below 1 MiB at the boot information whose flags bit 6 (memory map) is set ([`ex2-answer.md`](ch35/ex2-answer.md)) |
| ch35 ex3 | a memory test at `0x90000` (inside the legacy hole): the kernel refuses (`bm: memtest range is not usable RAM`, exit code 6, QEMU status 13) and `accept.py` rejects it ([`ex3-answer.md`](ch35/ex3-answer.md)) |
| ch35 ex4 | `ud2` + a vector-6 handler (step over `0F 0B`): the new lines appear and `accept.py` still accepts ([`ex4-answer.md`](ch35/ex4-answer.md)) |
| ch35 ex5 | `0x00800000` = directory 2, table 0; `0x00BFF123` = 2, 1023, offset 0x123; `0x00401000` = 1, 1 (not mapped: an unhandled page fault) ([`ex5-answer.md`](ch35/ex5-answer.md)) |
| ch35 challenge | a timer: remap the 8259 PICs (IRQ0 -> vector 32), PIT divisor 11932, `sti` + `hlt` until 5 ticks; EOI; `bm: timer 5 ticks`; still accepted (`challenge.patch`) ([`challenge-answer.md`](ch35/challenge-answer.md)) |
| ch35 doc | Intel SDM Vol. 3A section 5.7, Figure 5-12 (PDF page 3297 of the cached edition): W/R bit; a read of the unmapped page gives error code 0, the write 2 ([`doc-answer.md`](ch35/doc-answer.md)) |
| ch36 ex1 | the same C program linked statically and dynamically prints the same; the shared one `NEEDED libztimer.so.1` with a `$ORIGIN` RUNPATH, the static one does not mention the library; the Zig consumer imports the module as a path dependency ([`ex1-answer.md`](ch36/ex1-answer.md)) |
| ch36 ex2 | the shared library exports exactly 9 symbols, all at `ZTIMER_1.0`, soname `libztimer.so.1`; `abi_break` exports a 10th (`ztimer_internal_leaked`) ([`ex2-answer.md`](ch36/ex2-answer.md)) |
| ch36 ex3 | a one-slot set: `h1` = slot 0 generation 1, after cancel `h2` = slot 0 generation 2; cancelling `h1` again is `STALE` and `h2` still cancels ([`ex3.c`](ch36/ex3.c), [`ex3-answer.md`](ch36/ex3-answer.md)) |
| ch36 ex4 | `ztimer_memory_size`: 92 (cap 1), 400 (8), 444 (9), 44,048 (1000) = 48 + 44 per timer ([`ex4.c`](ch36/ex4.c), [`ex4-answer.md`](ch36/ex4-answer.md)) |
| ch36 ex5 | which of six changes break old binaries (add function: no; rename, add handle field, change a code, change an error case: yes; faster heap: no); a handle with an extra field and a changed code fail the layout assertions ([`ex5-answer.md`](ch36/ex5-answer.md)) |
| ch36 challenge | `ztimer_reschedule` as a real 1.1 change (`challenge.patch`): core (both sift directions), C interface, header, new version node `ZTIMER_1.1`, symbol list, `resched` in driver and model (54 checks); a program built against 1.0 runs against the 1.1 library ([`challenge-answer.md`](ch36/challenge-answer.md)) |
| ch36 doc | `build.zig.zon` fingerprint = `packed struct(u64) { id: u32 (random), checksum: u32 (CRC-32 of the name) }`; 0x0 is refused with a fresh random suggestion; valid for its name only ([`doc-answer.md`](ch36/doc-answer.md)) |
