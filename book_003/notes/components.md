# Reusable components and cautions from finished chapters (working notes)

### 04-building-the-development-workshop: Tools the user must install for later chapters (not present on the author's machine)
`sudo apt install mtools qemu-system-arm` (and `dosfstools iproute2 iputils-ping` are present).

### 05-processes-and-threads: For later chapters
- `src/launcher.zig` (`run`, `resolve`), `src/procfs.zig` (`readStat`, `statusField`, `countFds`), `src/futex.zig` (`Mutex`, `Condition`), `src/pool.zig` (`Pool`) are reusable: copy or import through a module.
- The test port range assigned to this chapter (19200-19299) is unused: nothing here needs the network.
- Not done: `clone` with explicit flags (threads are made by `std.Thread`), `vfork`/`posix_spawn`, process groups and sessions (job control), `waitid`, pidfd, namespaces, cgroups.

### 06-virtual-memory: For later chapters
- `book_003/chapters/06-virtual-memory/src/vm.zig` (`residentPages`, `faults`, `pageInfo`, `findRegion`) is the way to prove an allocator returns memory (Chapter 7) and what a loader built (Chapter 8); import it through a module.
- Not done: huge pages (THP, `MAP_HUGETLB`), NUMA, `mremap`, `madvise`/`MADV_DONTNEED` effects on pagemap, userfaultfd, swapping and the OOM killer (named in the text, not run), `mlock`, protection keys.

### 07-memory-allocators: Reusable by later chapters
- `book_003/chapters/07-memory-allocators/src/lib.zig`: `freelist.FreeList` (give it any 16-aligned buffer: Chapter 8's loader, Chapter 17's bootloader, Chapter 20), `arena.Arena`, `pool.Pool`/`PoolOf(T)`, `locked.Locked`, `torture.run` (test any allocator). Later chapters should reference them by number and path, not copy them.
- Tests that depend on addresses must align their storage (`align(256)`): without it the stack's alignment changes the torture counts from run to run (found by a pinned output that failed).
- Not done: no `mmap`-backed free list (the buffer is always given by the caller), no thread-local caches, no realloc-by-remap, no Windows.

### 08-executable-loading: Reusable by later chapters
- `book_003/chapters/08-executable-loading/zig-out/bin/eload` and the guests (`hello_raw`, `showstack`, `zigstd`, `perms`); `elf64.zig` (Ehdr/Phdr, `parse`); Chapter 9 can use `LD_SHOW_AUXV=1` and `--plan` to watch the interpreter start; Chapter 17's bootloader can reuse the parser and the `PT_LOAD` logic.
- Not done: no 32-bit, no ET_REL linking, no TLS by the loader, no `PT_GNU_STACK`/`RELRO`, no Windows. The `--drop` explanations of why a missing entry kills a glibc guest are verified only down to the function (gdb + nm), not to the glibc source.
- Caveat: `make test` needs `gdb`, `patch`, `gcc` (glibc static libs: `libc6-dev` provides `libc.a`) and a kernel that allows `MAP_FIXED_NOREPLACE` at 0x100000000000 and 0x200000000000.

### 09-dynamic-linking-and-runtime: Reusable by later chapters
- `libgreet` v1/v2, `host`, `loadhost`, `libshim.so`, `gotwalk` (usable on any program that has a lazy PLT: `gotwalk SYMBOL...` is hard-wired to its own program; the dl_iterate_phdr walking code is the reusable part), `ldfilter.py` (normalizes `LD_DEBUG` output).
- Not done or not tested: `ElfDynLib` (std's libc-free dlopen), dependency cycles, interposition between functions of one library, symbol versioning of our own library (version scripts: `Compile.setVersionScript` exists), `dlmopen`/namespaces, `RTLD_GLOBAL`/`RTLD_NOW` differences, Windows.

### 10-files-and-filesystems: For later chapters
- Reusable: `sys.zig` (`open`, `read`, `pread`, `preadAll`, `pwriteAll`, `statx`, `readFileAlloc`, `DirIter`, `ioctl`), `fsutil.zig` (`modeString`, `sortedNames`, `joinZ`), `tfs.zig` (`Image.format/open/mkdir/put/get/remove/lookup/readdir/fsck`), the `tfs` tool, `tfs_read.py`, `fuzz_tfs.py` (the model pattern), `fill_blocks.py` (copy it).
- Facts: `out/demo.img` sha256 `9299bc16...` is a fingerprint of this implementation. Directory sizes are file-system specific (tmpfs, btrfs, ext4 differ); `O_DIRECT` alignment rules differ between ext4 and btrfs (Chapter 11).
- Not done: no journal, no permissions or ownership in TFS1, no hard-link command, no `mount` (needs root and a kernel driver; FUSE is not covered).

### 11-storage-and-block-devices: For later chapters
- Reusable: `blk.zig`, `part.zig` (Chapter 16-17 read the same MBR/GPT; Project 3 combines `disktool` and `tfs`), `mkdisk.sh`, `flip.py` (smallest damage), the image build recipe.
- Chapter 17 (bootloader) can place a boot sector into sector 0 of `out/mbr.img` (bytes 0..439 are free; the table starts at 446).
- Not tested: real hardware, drives with 4096-byte logical sectors, GPT disks larger than 8 GiB's CHS limit (CHS is written but nothing reads it), `mtools` (not installed).

### 12-device-interfaces: For later chapters
- Reusable: `sysview` for any `/sys` reading; `devperm`; `make_fixture.py`'s pattern (fake `/sys` for deterministic tests); `devnode`.
- Chapter 13 (networking) can use `sysview net` as the starting point for interface discovery; Chapter 19 (hardware communication) can refer to `ioctl` request encoding.
- Not covered or not run: udev rules authoring, netlink uevents (the challenge polls instead), `mknod` (needs `CAP_MKNOD`), real hotplug, GPU/DRM, USB.

### 13-networking: For later chapters
- Reusable: `src/sys.zig` (errno, print, exit, sleep), `src/net.zig` (`addr`, `listen`, `dial`, `setNonblock`, `waitReadable`, `recv`, `send` with MSG_NOSIGNAL), `src/frame.zig` (`Decoder`, `encode`), `src/dns.zig`. Chapter 14 and 15 carry their own copies of `sys.zig` (Chapter 14's is a superset; Chapter 15's adds `nowMs`).
- `znet serve`'s `epoll` structure (per-connection buffer, EPOLLOUT only while a write is pending) is the pattern of Chapter 14's `workq` and Chapter 15's `zsup`.
- Not done: IPv6, TLS, non-loopback tests, `getaddrinfo`/NSS (needs libc), `SO_REUSEPORT`, `sendfile`/`splice`, UDP multicast.
- Environment facts: `net.ipv4.ping_group_range` = `0 2147483647` here (ping sockets work); `tcpdump`/`tshark` cannot capture on `lo` without privilege (Book 2 had the same limit).

### 14-interprocess-communication: For later chapters
- Reusable: `src/sys.zig` (adds `fork`, `waitFor`, `exitCode`, `pipe`, `read` (retries EINTR), `write`, `pollIn`, `getpid`); `src/fdpass.zig` (`sendFd`, `recvFd`, exported `sys`); `signals.zig`'s signalfd + `wait4(WNOHANG)` loop; `workq.zig`'s master loop; `shm.zig`'s futex mutex (`lock`, `unlock` are `pub`).
- Environment facts: `/proc/sys/fs/pipe-max-size` = 1048576, `/proc/sys/fs/mqueue/msg_max` = 10; `man 7 signal-safety` exists locally.
- Not done: SysV IPC (`shmget`, `msgget`, `semget`), `pipe2(O_DIRECT)` packet mode, `splice`/`tee`/`vmsplice`, threads (Chapter 5), futex priority inheritance, D-Bus, a real memory-ordering test on a weakly ordered CPU (only x86-64 was run: the chapter says so).
- Timing-sensitive demos (sleeps of 50-150 ms to make children die "before the parent looks") may flake on a very overloaded machine; the chapter says so.

### 15-services-and-process-supervision: For later chapters and Project 2
- Reusable: `src/config.zig` (`parse`, `Spec`, `Policy`), `src/zsup.zig` (the supervisor; `State`, `spawn`, `onExit`, `beginStop`, `handleCommand`), `src/zsupctl.zig`, `src/svc.zig` (test services: tick, exit, crash, serve, stubborn, noisy), `demos/lib.sh` (supervise/ctl/svclog helpers), `test_zsup.py` (the `Sup` class for scenario tests).
- Facts: a blocked signal mask survives `execve` (demo `sigmask.sh`); one SIGCHLD can stand for several deaths (Chapter 14); the first version of the supervisor froze because the output pipe's read end was blocking (documented in 15.7); the config parser's first test run found a duplicate-name bug (documented in 15.8).
- Not done: readiness protocol, dependencies (`after =`), cgroup-based stop, resource limits (`setrlimit`), user/group switching, log rotation by size, SIGCHLD fallback, running as PID 1.

### 16-understanding-the-boot-process: For later chapters
- Ports used by the tests: QEMU gdb stubs 19501 and 19502 (this chapter), 19601 (Ch17 loader gdb), 19611 (Ch17 exercise), 19621 (Ch18 monitor), 19631 and 19632 (Ch18 gdb). Don't run two copies of a test at once.
- Reusable: `qemu_lab.py` (boot, gdb, BIOS log), `uefi_boot.py PROGRAM.efi`, `parts.zig` (MBR/GPT), `mkinitramfs.sh`.
- Needs: `qemu-system-x86`, `ovmf`, `gdb`, `util-linux` (sfdisk), `cpio`, `poppler-utils` (pdftotext, for the manual checks), binutils, llvm (`llvm-mc`).
- Not done: no run of the Linux lab on a stock Ubuntu kernel without the one-time `sudo install` (the stored transcript is replayed); no ARM boot flows; no Secure Boot/TPM (said in §16.8).

### 17-building-a-bootloader: For later chapters
- Disk layout (LBA 0 stage 1; 1-64 entry+loader at 0x7E00; 65-256 kernel ELF read to 0x20000; 257 command line at 0x7000) and `BootInfo` are the contract used by Chapter 18's kernel and by Project 5. Memory plan: page tables 0x1000-0x3FFF (1 GiB identity map, 2 MiB pages), E820 table 0x6000 (count + 24-byte entries at +0x10), stack top 0x1F000, kernel linked at 1 MiB.
- `qemu_boot.py` (`boot`, `gdb`, `with_cmdline`, exit-code decoding), `mkdisk.py`, `corrupt.py`, `uefi_boot.py`, `src/{bootinfo,serial,cmdline}.zig`.
- Ports: 19601 (loader gdb), 19611 (exercise 5).
- Limits stated in §17.10 (no disk-error handling beyond carry, 1 GiB map, fixed kernel location, no ACPI pointers, no Secure Boot).
- UEFI descriptor count under OVMF differs by one between ways of starting the same firmware (118/119): not pinned.

### 18-interrupts-and-exceptions: For later chapters
- `kernel/{cpu,gdt,idt,isr,pic}.zig` are the interrupt layer for Chapter 19 (hardware access) and Project 5; `isr.register(vector, handler)`, `pic.init(mask1, mask2)`, `pic.eoi(irq)`, `pic.startTimer(hz)`, `cpu.waitForInterrupt()`.
- Ports: 19621 (QEMU monitor for the keyboard test), 19631 and 19632 (gdb).
- QEMU `-d int` log line format: `N: v=VV e=EEEE i=I cpl=C IP=CS:RIP ...` (i=1 for a software interrupt).
- Needs `poppler-utils` (pdftotext) for the manual checks, and the SDM page numbers refer to the cached edition.

### 19-communicating-with-hardware: Reusable (names and paths for later chapters)
- `src/hw.zig` (port I/O, MMIO helpers, COM1, `exit`, `readMsr`, `cpuidVendor`), `src/pci.zig` + `src/pcidecode.zig` (config mechanism #1, scan, BAR probe and decode), `src/start.zig` + `link.ld` (multiboot entry), `src/lib.zig` (one module for solutions), `qrun.py` (run a guest headless; `monitor_info_pci`; `command()` builds the QEMU line). Chapters 16-18 may reuse the multiboot guest pattern.

### 19-communicating-with-hardware: Caveats
- Pinned guest output is for QEMU 10.2.1 + SeaBIOS (BAR addresses, device order); `python3 test_guests.py --update` rewrites `expected/` after a QEMU upgrade (read the diff).
- The dynamic hang of a non-volatile wait loop is not demonstrated (timing-dependent): the machine code is the evidence.
- Not cached but cited: QEMU's `edu.html`, `fw_cfg.html`, `pci-testdev.html` (GPL-2 docs; URLs in the chapter); copies were fetched to read them. The 16550 register map is cited from memory of the data sheet (not fetched) and says so.
- Windows VM not used.

### 20-embedded-systems: Reusable
`src/rv.zig` (virt UART, `exit`, `mtime`, `csrr`), `src/avr.zig` (USART0, Timer 1 1 ms tick, `delayMs`, `sleepForever`), `src/bus.zig` (`Spi`, `I2c` generic over a Pins type), `src/bus_test.zig` exports the simulated chips (`Eeprom`, `FlashId`, `Loopback`, `SpiPins`, `I2cPins`), `src/start_rv.zig`, `src/start_avr.zig`, `src/start_thumb.zig`, linker scripts `rv.ld`, `avr.ld`, `thumb.ld`, `rvrun.py`, `debug.sh`. Chapter 18 can add a trap vector to `start_rv.zig` (mtvec) and an AVR interrupt vector; the timer here is polled.

### 20-embedded-systems: Caveats
- Not run: RISC-V 32-bit, Cortex-M3 (built only), any real board, any real SPI/I2C device (simulated chips written for this chapter), JTAG/SWD.
- The `misa` decoding and the Cortex-M3 memory sizes are from memory (the privileged RISC-V spec and the Stellaris data sheet are not cached) and the chapter says so.
- The first AVR linker script kept `.vectors` as its own section and simavr then read the wrong flash bytes for `.data` (the chapter says why it merged them and that the mechanism is a guess).
- `ex5` row above: remove the bracketed note when merging.


## Wave 2 (chapters 21-36)

### 21-command-line-utilities: For later chapters
- `book_003/chapters/21-command-line-utilities/src/{cli,io}.zig` are the reusable pieces (option parser; 64 KiB streaming `Input` and buffered `Out`); `difftest.py` is a ready harness for "rewrite versus original" (`--zu`, `--tool`, `--random`, `--expect-fail`); Project 1 (Chapter 31) can start from `zu`.
- Facts established: GNU `wc` pads to the digits of the total size of the regular files named (7 for a pipe/device/directory operand, none for one file and one count); `wc -w` in the C locale treats byte 0xA0 as a separator; `head` and `tail` say `cannot open 'x' for reading`; `uniq`'s second operand is an OUTPUT file; `seq` rejects a zero increment before it looks at LAST.
- Not done: no real `info coreutils` text was fetched or cached (the chapter says it checked behaviour by experiment); no run on another libc or another coreutils version.

### 22-shells-and-command-interpreters: For later chapters
- `zish` is reusable as a test driver (`-c`, scripts) and as the "shell side" of Project 2 (supervisor): `jobtest.py` shows how to drive an interactive program on a pty (`pty.fork`, `select`).
- Facts established: dash gives status 2 for a failed redirection (bash 1), includes `.` and `..` in `.*`, runs an ENOEXEC file as a script, and `"$@"` with no parameters is no field; pipeline stages race, so any random test of concurrent stages must avoid shared files and SIGPIPE timing.
- Not done: no comparison against bash; no `SIGCHLD` handler; the POSIX Shell Command Language was not fetched or cached (the chapter says the behaviour was verified against dash).

### 23-system-libraries-apis-and-abis: Reusable by later chapters
- `abicheck.py` (`OLD NEW`, each a revision name or `LIBDIR:INCDIR`), `consumer/abi_layout.c`, the version-script pattern (`maps/*.map`) and the per-revision `build.zig` loop: Project 6 (a reusable component) should use them. `dis.sh FILE FUNCTION` prints one function of an object file without addresses.
- Chapter 24 is linked from the text by relative link; Chapter 25 is referred to by number only.

### 24-runtimes: Reusable by later chapters
- `src/rt.zig` is the runtime for Chapter 25's compiler output and the bare-metal-free parts of Projects 5 and 6 (entry stub, `Process`, `atexit`, `put`/`print`/`flush`, `heap()`, `panic`); `src/green.zig` is a complete cooperative scheduler (`init`, `spawn`, `yield`, `joinAll`); `src/vm.zig` + `mu_ref.py` + `mu_gen.py` + `fuzz_mu.py` are a pattern for testing any allocator/collector against a model with a "must catch the bug" control; `rtdeps.sh PROG...` (static dependency table) and `compare.sh`, `envcost.sh`.
- Not done, said in the text: blocking system calls inside green threads, guard pages for green stacks, a PIE runtime (relocations), `.init_array` constructors, a multi-threaded runtime, a generational or incremental collector.

### 25-compilers-and-toolchains: For later chapters
- Reusable: `tlrun.py` (compile and run Tiny programs), `gen_prog.py` (random program generator + model, a pattern for differential tests), `fuzz_zc.py` with `--control`, `zcc.sh`, `toolchain/*.sh` (cross, glibc, rt, archive demos).
- Chapter 26 links back to this chapter for what compilers and linkers do with flags.
- Not done: no register allocation or SSA, no debug information, no error recovery after the first error; the aarch64, riscv64, arm and Windows outputs of §25.11 were not run (no emulator installed); the optimizer is peephole rules, not a general framework.

### 26-systems-security: For later chapters
- Reusable: `trial.py` (first output line and exit/signal of a command, addresses removed: pins crashes), `hcheck.zig` (`analyze(bytes)`), `sandbox.zig`'s `filter` (allowlist builder), `challenge_privsep.zig` (privilege separation pattern; Project 4's restricted loader can reuse it), `serve.zig`'s `openat2` call, `fuzznotes.zig` (the mutation fuzzer pattern with the last-input-on-stderr trick), `fuzz.sh`, `mksite.sh`.
- Not done or not run: Zig's coverage-guided fuzzer; sanitizers on C code (AddressSanitizer pointed to the cached LLVM page, not run); anything as root; seccomp argument filtering and `SECCOMP_RET_USER_NOTIF`; SELinux/AppArmor; the Windows equivalents; the exact canary results are tied to gcc 15.2.0's frame layout (the table runs with ASLR off to keep it reproducible).
- A process killed by `abort` may still invoke the machine's crash handler (apport here): `trial.py` and the checkers set `RLIMIT_CORE` to 0 so tests do not spend time on it. A shell script must not run a crashing program as the last command of a subshell (the outer shell prints `Aborted (core dumped)`): `fuzz.sh` shows the workaround.

### 27-reliability-and-failure-handling: For later chapters
- `src/wal.zig` (`Store(File, verify_crc)`), `src/simdisk.zig` (`SimDisk`) and `src/retry.zig` (`Policy`, `delay`, `run`, `FakeSleeper`) are reusable: Chapter 15's supervisor style restart limits can use `retry.zig`; a Project 3 filesystem tool can reuse `SimDisk.image` for crash tests.
- Ports: none used. Files are created under `out/` and `mktemp -d`.

### 28-performance-and-data-oriented-design: For later chapters
- `src/bench.zig` (`measure`, `Stats`, `ratio`, `nowNs`) is a reusable harness; `sampleprof.py` + `perflab hot` is a reusable sampler (x86-64 only).
- Ports: none.

### 29-debugging-systems-software: Reusable by later chapters
`tidy.py` (normalizes Zig panic text), `run_fault.sh`, `ddmin.py` (delta debugging), `bisect_demo.sh`, `attach.sh`, `qemu_trace.py` (QEMU `-d int` events for Chapter 18's kernel), `sessions/*.gdb`. Needs: `gdb`, `lldb`, `valgrind`, `strace`, `ltrace`, `llvm-symbolizer`, `llvm-dwarfdump`, `qemu-system-x86`, `git`, `man-db` (optional: the doc exercise skips cleanly without `man 7 signal`). Chapter 29's QEMU section needs Chapter 18's `out/disk.img` and `zig-out/bin/kernel`.

### 30-documentation-and-maintenance: Reusable by later chapters and Project 6
`tools/doccov.py`, `tools/apidiff.py`, `tools/synccheck.py` (pattern), `tools/adrcheck.py`, `tools/linkcheck.py`, `tools/examples.py [--module NAME=PATH]`, `ci/ci.sh`, the layout of `docs/`, `man/`, `docs/adr/`. Needs: `zig`, `python3`, `groff` (man page lint), `man` and `col` (rendering; the man-pages(7) check skips without `man 7 man-pages`), `nm`, `gcc` (only `abi_demo.sh`, C caller). No ports.

### 31-project-unix-utility-suite: For later chapters
- Reusable: `src/cli.zig` (Parser with GNU conventions, Out, Source, strerror, ListOut for tests), `accept.py` + `model.py` as the template of an acceptance suite with a model oracle, seeded random cases and controls.
- `python3 -I` does not put the script's directory on `sys.path`: scripts that import siblings insert it themselves.
- Not tested: locales other than C, files over 4 GiB, special files, signals during output, `SIGPIPE` semantics (a closed pipe ends the program quietly with status 1).

### 32-project-process-supervisor: Chapter 15 needs a fix (for the lead to decide)
`book_003/exercises/solutions/ch32/zsup-shutdown-fix.patch` applies with `patch -p1` from `book_003/chapters/15-services-and-process-supervision/`: `shutdownDone` in `src/zsup.zig` returns false after `beginStop` cancelled a pending restart, so the loop waits for ever in `epoll_wait(-1)`. Scenario: `zsup` with a service in backoff, then SIGTERM or `zsupctl shutdown`. Chapter 15's tests do not cover it. If the patch is applied, Chapter 15's README line numbers (`{{fn: ...}}` listings of `zsup.zig`) must be regenerated (`make readme` there) and `make test` re-run; then `alt/zsup` passes all 17 scenarios and the control in this chapter's Makefile (`! accept.py --sup alt/zsup --only stop-during-backoff`) and `ex3_shutdown_bug.py` (which expects the unpatched behaviour) must be changed.

### 32-project-process-supervisor: For later chapters
- Reusable: `accept.py`'s `Sup` class (start a supervisor in its own process group, wait for a log line with a limit, send signals, clean up leaked processes by `pgrep -f DIR/`) is a harness for any daemon.
- Ports: none used (everything is files, signals and processes).
- Not tested: services that fork children of their own (only the started process is signalled, not its group), more than 32 services, restarts under memory pressure, clock changes.

### 33-project-filesystem-image-tool: For later chapters
- Reusable: `fatput.py` (FAT populator), `fixtures.py` (deterministic images with judges), `accept.py` + `model.py`; the Python second implementation `alt/imgtool`.
- Not tested: exFAT, NTFS, files over 4 GiB, 4096-byte sectors, a damaged FAT beyond one unit test and hand-made cases, GPT backup header disagreement, characters outside the BMP in names.
- The `fsck.fat -v` without `-n` waits for input: always use `-n`.

### 34-project-restricted-executable-loader: For later chapters
- Zig 0.17.1 facts: `std.process.Init`, `init.minimal.args.iterate()`; `linux.fork()`, `linux.wait4(pid, *i32, ...)` takes a **signed** status pointer, `linux.W.TERMSIG` returns a `linux.SIG` enum (use `@intFromEnum`); `linux.prctl(@intFromEnum(linux.PR.SET_NO_NEW_PRIVS), ...)`, `linux.syscall3(.seccomp, 1, 0, ptr)`; `linux.setrlimit(.CPU, &linux.rlimit{ .cur, .max })`; `linux.sigaction(sig, null, &old)` to read a handler; for a freestanding guest every root file must define `pub export fn _start()` itself (Zig's start code claims the name otherwise: "exported symbol collision: _start"); a `callconv(.naked)` entry takes its inline assembly string as a `pub const` text and `[entry] "X" (&fn)` operand; `exe.image_base`, `exe.pie = true` give ET_EXEC/ET_DYN; a Zig static-PIE has 3 RELATIVE relocations per string-slice table and a `PT_DYNAMIC` with only RELA/SYMTAB/STRTAB/HASH tags; the compiler removes a store to constant memory (UB): use inline assembly to test a read-only page.
- The ports of this chapter's range (18650-18699) are unused: nothing here uses the network.
- Not done: `PT_GNU_RELRO` (the challenge), unmapping the loader's leftovers in the child, fuzzing the parser, `execve` of a helper.

### 35-project-bootable-bare-metal-program: For later chapters
- Zig 0.17.1 facts: a freestanding x86 target needs `.cpu_features_sub = featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 })` + `.soft_float` (as Chapter 19); `exe.setLinkerScript(b.path("link.ld"))`; `.strip = false` keeps symbols for gdb/nm in ReleaseSmall; `comptime { @setEvalBranchQuota(...); var text: []const u8 = ...; asm (text ++ table); }` builds 32 interrupt stubs (the quota must grow with the loop: 10000 was enough for 32 vectors, 200000 for 48); `packed struct(u64)` for an IDT gate and `packed struct(u48)` for the lidt/lgdt operand; `asm volatile (... ::: .{ .eax = true, .memory = true })`.
- QEMU facts: `qemu-system-x86_64`'s gdb stub speaks the 64-bit register layout (a 32-bit ELF in gdb fails with "g packet reply is too long"): use `qemu-system-i386` for 32-bit guests. A triple fault under `-no-reboot` makes QEMU exit with status 0 (a clean finish gives 1). `-d int -D FILE` logs exceptions with 16-digit `IP=` and `CR2=` fields.
- Ports: 18651 (the gdb stub of exercise 2). Do not run two copies of `make test` at once.

### 36-project-reusable-systems-component: For later chapters
- Zig 0.17.1 facts: `b.addLibrary(.{ .name, .linkage = .static|.dynamic, .version = .{...}, .root_module })`; `lib.version_script = b.path("x.map")` works (an exported-symbol list with `ZTIMER_1.0 { global: ztimer_*; local: *; };`); `.bundle_compiler_rt = true` on a static library is needed or C programs fail with `undefined reference to __zig_probe_stack`; `.sanitize_c = .off` on the module keeps `__ubsan_handle_*` out of the exported symbols; `b.option(std.builtin.OptimizeMode, ...)` with default `.safe` (the enum is `debug safe fast small`, not `ReleaseSafe`); `b.addModule("name", .{...})` + `b.dependency("name", .{}).module("name")` + `.dependencies = .{ .name = .{ .path = "../../lib" } }` in the `.zon`; a new `.zon` needs `.fingerprint` (run once with `0x0` and copy the suggestion; the suggestion is random each time, the upper 32 bits are the CRC-32 of the package name); `export fn ... callconv(.c)` with `?*anyopaque`, `?*T` and `extern struct` parameters passes through the C ABI by value (an 8-byte handle in registers).
- Not run/known: the static library is about 6 MB and the shared one about 3 MB (debug information and compiler runtime); nothing in the book depends on those sizes.

### appendices: Files
B Zig reference (0.17.1) · C Linux system calls · D process and thread · E virtual memory · F ELF · G C ABI and interoperability · H x86-64 for systems code · I BIOS and UEFI · J hardware interfaces · K QEMU setup and debugging · L filesystem and partition · M networking · N cross-compilation · O testing checklist · P project documentation template (also `book_003/templates/project-documentation.md`, listed in the appendix and compared by the test).

### appendices: `tools/run_tests.sh`
Already covers `book_00[23]/appendices` if the lead adds it to the default `dirs` (Book 2's appendices were added the same way; the line currently has `book_00[23]/appendices`). Needs: zig 0.17.1, gcc, llvm-mc, llvm-readobj, qemu-system-x86_64 and qemu-system-riscv64, gdb, sfdisk, mkfs.ext4, mkfs.fat, fsck.fat, tshark, lspci, strace, xxd, file, python3.

### appendices: Notes for other chapters
- Chapters 21-36 are referred to by number only (no links). Appendix O names Chapter 27 (reliability) and Appendix P names Chapter 30 (documentation) that way.
- Appendix B's table of removed/renamed APIs is the compact form of `book_003/notes/zig-0.17.1-facts.md`; if later chapters find more, add `zigprobe.sh` rows rather than prose.
- `tshark` on this machine reads captures only from standard input (`-r -`), as noted in Book 2.
- `mtools` and `qemu-system-arm` were not installed when these were written (Appendices L and K say so).
