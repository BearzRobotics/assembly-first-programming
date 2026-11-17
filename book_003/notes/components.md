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
