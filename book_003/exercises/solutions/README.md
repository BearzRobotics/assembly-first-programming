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
