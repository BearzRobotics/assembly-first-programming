# Appendix A — Linux, WSL, and Virtual-Machine Setup, Troubleshooting, and Tested Versions

Chapter 2 §2.1 has the short version. This appendix adds details, a guide to **virtual machines** for computers that cannot run the book natively, and a troubleshooting list. The Windows and virtual-machine steps follow the **official documentation** of Microsoft, VirtualBox, Ubuntu, and UTM, linked throughout; the Linux-side steps were run on the toolchain listed in §A.5. §A.3.4 says exactly what was and was not tested.

## A.1 What you need

| Requirement | Details |
|---|---|
| Processor | x86-64 (Intel or AMD). Check with `uname -m` (prints `x86_64`). ARM computers (`aarch64`/`arm64`) cannot run these programs natively: see §A.3. |
| Operating system | Linux on an x86-64 computer; **Windows** 10 version 2004 (build 19041) or later / Windows 11 with WSL (§A.2); or **any other computer** through a virtual machine (§A.3). |
| Disk | A few hundred MB for the tools. |
| Terminal | Any Linux terminal; on Windows, Windows Terminal or the Ubuntu app. |

## A.2 Windows: install and check WSL

Official reference: [Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install).

1. Open PowerShell or Command Prompt **as administrator**.
2. `wsl --install`, then restart. By default this installs Ubuntu. On first launch it asks for a Linux username and password.
3. To see other distributions: `wsl --list --online`. To install a specific one: `wsl --install -d <DistroName>`. The book is tested on Ubuntu; other distributions work if you can install the same tools, but package names and versions may differ.
4. Verify the version: `wsl -l -v` (or `wsl --list --verbose`). The `VERSION` column should be `2`. If it says `1`, run `wsl --set-default-version 2` for future installs; see Microsoft's [Basic commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands) and [Compare WSL versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions) for converting an existing distribution.
5. Keep WSL current: `wsl --update`. To restart every WSL instance: `wsl --shutdown`.

### Where to keep your files

Microsoft's guidance ([Working across file systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems)): for the best performance, store files in the WSL (Linux) file system when you work with Linux tools. So create your project under your Linux home directory (`~`), not `/mnt/c/...`.

```console
$ mkdir -p ~/asm-book && cd ~/asm-book
```

To open the current Linux folder in Windows File Explorer, run `explorer.exe .` (note the final period). The same files are visible from Windows at `\\wsl$`.

### Editors

Any editor works inside Linux (`nano`, `vim`). For Visual Studio Code on Windows, install its WSL support: [Developing in WSL](https://code.visualstudio.com/docs/remote/wsl).

## A.3 Everything else: a virtual machine

A **virtual machine** (VM) is a complete computer simulated by a program. You install Linux into it as if it were a real computer, and everything in the book runs *inside* that Linux. This is the route for macOS, for any computer with an ARM processor, and for anyone who simply prefers not to use WSL.

The question that decides everything is the **processor type** of your real computer, because the book's programs are machine code for **x86-64**.

| Your computer | What to use |
|---|---|
| Linux on x86-64 | Nothing: you already have it (or use a VM if you prefer to keep the book separate). |
| Windows on x86-64 | WSL 2 (§A.2). A VM (§A.3.1) also works. |
| **macOS on an Intel Mac** | **VirtualBox** with an x86-64 Ubuntu (§A.3.1). |
| **macOS on Apple Silicon** (M1 and later) | Not VirtualBox (see below). Use **UTM**, which *emulates* an x86-64 PC (§A.3.2), or another x86-64 computer. |
| Windows or Linux on an ARM processor | The same situation as Apple Silicon: emulate x86-64 (§A.3.2) or use another computer. (WSL on an ARM Windows PC installs an ARM Linux, which cannot run these programs.) |
| Any computer, or a very slow one | Another x86-64 Linux machine you can reach over SSH, for example a rented cloud server. |

In every case, finish by checking that you really have x86-64: open a terminal in the new Linux and run `uname -m`. It must print `x86_64`. If it prints `aarch64`, you have the wrong kind of Ubuntu image (see §A.3.3).

### A.3.1 VirtualBox (Intel Macs, and Windows or Linux if you prefer a VM)

**VirtualBox** is a free virtualization program for Windows, Linux, and Intel Macs. It runs an operating system for the *same* kind of processor as your computer, which is exactly what you want when your computer is x86-64.

1. Install VirtualBox from the official [downloads page](https://www.virtualbox.org/wiki/Downloads). Choose the package for your computer ("Windows hosts", "macOS / Intel hosts", or a Linux distribution).
2. Download an **x86-64 Ubuntu image** from [ubuntu.com/download](https://ubuntu.com/download): the *Desktop* edition if you want a graphical desktop, or the *Server* edition for a text-only system (this book is terminal-based, so the server edition is enough, and lighter). The file name should contain `amd64`, not `arm64`.
3. Follow Ubuntu's official tutorial, [How to run Ubuntu Desktop on a virtual machine using VirtualBox](https://ubuntu.com/tutorials/how-to-run-ubuntu-desktop-on-a-virtual-machine-using-virtualbox). Points from it that matter here:
   - VirtualBox 7 and above has an **Unattended Guest OS Install** feature that fills in the installer for you. You choose a username, a password, and a host name (**without spaces**).
   - Tick the **Guest Additions** box: it enables a resizable window and other conveniences, and it is "highly recommended".
   - Give the VM enough memory and CPUs for good performance. The tutorial recommends around 8 GB of RAM for the desktop edition. The book's tools and examples are tiny; the desktop is what uses the memory, so on a smaller computer choose less memory or the server edition.
4. Start the VM, wait for the installation to finish, log in, and open a terminal. Run `uname -m` (it must print `x86_64`), then continue with §A.4.

### A.3.2 UTM (Apple Silicon Macs and other ARM computers): emulating x86-64

**Why not VirtualBox?** VirtualBox runs guests of the *same* processor type as the host. For Apple Silicon, its current manual says so plainly:

> "macOS/Arm 64 (Apple silicon) hosts have the following limitations: x86-based guest operating systems will not run. Arm(AArch64) guests only."
> — VirtualBox User Manual, *Known Limitations* ([virtualbox.org/manual](https://www.virtualbox.org/manual/UserManual.html))

You could run an ARM Linux that way, but these programs are x86-64 machine code, so they would not run in it.

**What works is emulation.** An emulator is a program that *imitates* a different processor, instruction by instruction, so an x86-64 operating system runs on an ARM Mac, more slowly. **UTM** is a free Mac application built on **QEMU**, a long-established open-source emulator. Its home page states: "UTM uses Apple's Hypervisor framework to run ARM64 operating systems on Apple Silicon at near native speed. Slower emulation covers Intel x86/x64 on Apple Silicon" ([mac.getutm.app](https://mac.getutm.app/)). Its documentation explains the setting that matters:

> "Architecture: This is the CPU architecture that should be emulated by UTM. … Virtualization requires the guest architecture to match the host. That means x86_64 for Intel Macs and aarch64 for Apple Silicon. If the guest architecture does not match the host, virtualization will not be used even if enabled in the QEMU settings."
> — UTM documentation, [Settings (QEMU): System](https://docs.getutm.app/settings-qemu/system/)

So on Apple Silicon you choose the **x86_64** architecture, which makes UTM emulate rather than virtualize.

1. Install UTM from its official site, [mac.getutm.app](https://mac.getutm.app/) (see also its [documentation](https://docs.getutm.app/)).
2. Download an **x86-64 Ubuntu image** (file name containing `amd64`; the Server edition is a good choice here, because emulation is slow and a desktop makes it slower).
3. Create a new VM in UTM, choose **emulation** (not virtualization), set the architecture to **x86_64**, attach the Ubuntu ISO, and install Ubuntu as you would on any computer.
4. Log in, open a terminal, run `uname -m`: it must print `x86_64`. Then continue with §A.4.

What to expect: everything *works* (assembling, linking, running, `gdb`, `make`) because inside the VM it is an ordinary x86-64 Linux. It is slower than a real PC. The book's programs are tiny, so typing, building, and single-stepping feel fine; heavier steps such as rebuilding the PDF or the QEMU exercises in Part V (BIOS, UEFI, RISC-V) are emulation *inside* emulation and will be noticeably slow. If that becomes a problem, use another x86-64 computer for those chapters.

### A.3.3 Which image? A common mistake

Ubuntu publishes images for several processor types. For the book you need the **x86-64** one (`amd64` in the file name). On an Apple Silicon Mac, the downloads that VirtualBox and UTM's "virtualize" mode prefer are **ARM64** (`arm64`): they install and run fast, and they are the wrong ones here. The telltale sign is `uname -m` printing `aarch64` after installation.

### A.3.4 What was and was not tested

**Not tested:** VirtualBox and UTM themselves were not run while this appendix was written. The development machine is a Windows computer running WSL 2, with no macOS and no graphical VM tools, so the steps above follow the official documents linked in them.

**Tested:** the principle that matters. Using QEMU's x86-64 system emulator (`qemu-system-x86_64`, version 10.2.1) in pure software-emulation mode (`-accel tcg`, which is the mode an Apple Silicon Mac must use), an x86-64 Linux kernel was booted with the book's `hello` program (built from `chapters/02-first-executable/hello.asm`) as the only program in the system. It printed `Hello, world!` and exited normally with status 0. (The kernel then reported "Attempted to kill init!", which is expected: the first process of a system is not supposed to exit.) That shows that an emulated x86-64 machine runs the book's executables unchanged. It was a minimal system, not a full Ubuntu installation, so the speed and setup experience of a full Ubuntu in UTM remain untested.

> **Look it up.** [QEMU documentation: System Emulation](https://www.qemu.org/docs/master/system/index.html) (what UTM is built on), [VirtualBox User Manual](https://www.virtualbox.org/manual/), [UTM documentation](https://docs.getutm.app/).

## A.4 Install the tools

**The core tools** (everything you need for Chapters 1 to 23):

```console
$ sudo apt update
$ sudo apt install llvm make binutils lldb gdb gcc strace git
```

| Package | What it is for | First used |
|---|---|---|
| `llvm` | `llvm-mc` (the assembler), `llvm-objdump`, `llvm-objcopy`, `llvm-nm`, `llvm-readelf` | Chapter 2 |
| `make` | runs the build commands | Chapter 2 |
| `binutils` | `ld` (linker), `objdump`, `readelf`, `nm` | Chapter 2 |
| `lldb` | the debugger this book prefers (part of LLVM) | Chapter 2 |
| `gdb` | the other common debugger; every GDB command in the book has an LLDB equivalent in Appendix E | Chapter 2 |
| `gcc` | a C compiler (also the linker driver in Chapter 25) | Chapter 25, installed now for convenience |
| `strace` | shows a program's system calls | Chapter 2 §2.8 |
| `git` | downloads the book's repository | now |

**Optional and later:**

| Package | What it is for | When |
|---|---|---|
| `lldb` | a second debugger (Appendix E §E.2) | optional; any time |
| `clang` | a second C compiler (Chapter 25) | Chapter 25 |
| `ltrace` | shows a program's library calls (Appendix E §E.6) | Chapter 25 |
| `lld` | LLVM's linker, including `lld-link` for Windows programs (the optional Windows project) | Chapter 25, optional |
| `wine` | runs the Windows program built in Chapter 25 | Chapter 25, optional |
| `qemu-system-x86`, `ovmf` | runs the BIOS and UEFI programs (`ovmf` is the UEFI firmware image) | Chapters 27 and 28 |
| `poppler-utils`, `python3-reportlab`, `python3-markdown-it`, `python3-pygments` | build the book as PDF, text, Markdown and HTML (`make pdf`) | only if you build the book |

### A.4.1 Emulators for the capstone chapters (no hardware needed)

Chapters 27 to 30 run programs on machines that are not a Linux process: a PC's BIOS, UEFI firmware, an Arduino Uno (an AVR microcontroller) and a RISC-V computer. **You do not need any of that hardware.** Every one of those chapters is tested in an emulator, and the book says in each chapter what was and was not tried on real hardware. Install the emulators and the linker once:

```console
$ sudo apt install qemu-system-x86 ovmf qemu-system-misc qemu-system-riscv lld simavr
```

| Package | What it gives you | Used in |
|---|---|---|
| `qemu-system-x86` | `qemu-system-x86_64`: a PC with BIOS | Chapter 27 |
| `ovmf` | the UEFI firmware for that PC, in `/usr/share/OVMF/` | Chapter 28 |
| `qemu-system-misc` | `qemu-system-avr`, with a model of the Arduino Uno (`-machine arduino-uno`) | Chapter 29 |
| `qemu-system-riscv` | `qemu-system-riscv64`, with the `virt` machine | Chapter 30 |
| `lld` | `ld.lld`, LLVM's linker, which links AVR and RISC-V programs (GNU `ld` on a PC links only x86 programs) | Chapters 29 and 30 |
| `simavr` | a second, command-line AVR simulator | Chapter 29 |

**Optional.** `gcc-avr binutils-avr avr-libc` are the standard AVR compiler and tools. The book assembles with `llvm-mc` and uses these only to compare (what `avr-gcc` emits for the same C). `avrdude` uploads a program to a real Uno: install it only if you own a board, and see Chapter 29 for what was tested.

**Package names.** These are the Ubuntu and Debian names, checked against the machine the book was written on. Other distributions split QEMU differently (the AVR and RISC-V emulators may be in separate packages, or in one `qemu-system` package), so search your package manager for `qemu-system-avr` and `qemu-system-riscv64`. `make check-tools` lists which of these programs it can find.

**For the "other languages" examples** (optional; the Transfer sections and Chapter 24 compare the assembly with C, Rust, Zig, and Python, and every one of those examples can be rerun):

| Tool | How to get it |
|---|---|
| Python 3 | already part of Ubuntu (`python3`) |
| Rust (`rustc` and `cargo`) | the official installer, [rustup](https://www.rust-lang.org/tools/install) (not an `apt` package) |
| Zig | a release from [ziglang.org/download](https://ziglang.org/download/) |

Rust and Zig change quickly; the book was tested with rustc 1.99.1 and Zig 0.17.0, and `reference/language-checks/README.md` says what to do if a check fails on a newer version.

**Everything at once:**

```console
$ sudo apt install llvm make binutils gdb lldb gcc clang strace ltrace git qemu-system-x86 poppler-utils python3-reportlab python3-markdown-it python3-pygments
```

I checked that every package name in these commands exists on Ubuntu 26.04 (with a simulated install, `apt-get -s install ...`). On a different distribution the names, and the versions you get, may differ. From the repository root, `make check-tools` reports what is present.

**Getting the book's files.** The repository holds every program, test, and solution:

```console
$ git clone https://github.com/BearzRobotics/assembly-first-programming.git
$ cd assembly-first-programming
$ make check-tools
```

## A.5 Tested versions

The book's examples and every captured output were produced on:

| Component | Version |
|---|---|
| OS | Ubuntu 26.04.1 LTS, under WSL 2 (kernel `6.18.54.1-microsoft-standard-WSL2`) |
| LLVM (`llvm-mc`, `llvm-objdump`) | 21.1.8 |
| GNU binutils (`ld`, `objdump`, `readelf`) | 2.46 |
| GDB | 17.1 |
| GCC | 15.2.0 |
| Clang | 21.1.8 |
| GNU Make | 4.4.1 |
| LLDB | 21.1.8 |
| rustc / cargo | 1.99.1 |
| Zig | 0.17.0 |
| Python | 3.14.4 |
| strace | 6.19 |
| ltrace | 0.7.91 |
| QEMU (`qemu-system-x86_64`, `-avr`, `-riscv64`) | 10.2.1 |
| LLD (`ld.lld`) | 21.1.8 |
| OVMF (package `ovmf`) | 2025.11 |
| avr-gcc (comparison only) | 14.3.0 |

Differences with other versions are usually cosmetic: disassembly formatting, warning text, or GDB message wording. One specific note: `llvm-mc` reads AT&T syntax unless a file starts with `.intel_syntax noprefix`, which is why every example does.

## A.6 Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `wsl --install` shows help text instead of installing | WSL is already installed. Run `wsl --list --online`, then `wsl --install -d <DistroName>` (Microsoft, [Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install)). |
| The install hangs at 0.0% | Download first: `wsl --install --web-download -d <DistroName>` (same page). |
| Errors about virtualization | Virtualization must be enabled in the computer's BIOS/UEFI settings, and the *Virtual Machine Platform* Windows feature must be on. The BIOS menu differs per computer. See Microsoft's [Troubleshooting WSL](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting). |
| `E: Unable to locate package llvm` | Run `sudo apt update` first. |
| `llvm-mc: command not found` after installing | Close and reopen the terminal; check with `command -v llvm-mc`. On some systems the tools are installed with a version suffix (`llvm-mc-21`); install the `llvm` package or ask `ls /usr/lib/llvm-*/bin`. |
| `uname -m` prints `aarch64` | Your Linux is for ARM, so it cannot run these programs. If your computer is ARM, emulate x86-64 with UTM (§A.3.2); if it is x86-64, you downloaded the wrong Ubuntu image (§A.3.3). |
| In VirtualBox on an Apple Silicon Mac, an x86-64 Ubuntu will not start | Expected: VirtualBox cannot run x86 guests on Apple Silicon (§A.3.2). Use UTM with the x86_64 architecture. |
| The VM is very slow | On Apple Silicon this is the price of emulation (§A.3.2): use the Server edition, give the VM more memory if you can, or use another x86-64 computer. On other computers, check that virtualization is enabled in the BIOS/UEFI. |
| Builds are very slow | You may be working under `/mnt/c`. Move the project into your Linux home directory (§A.2). |
| `ld: cannot find ...` or `Permission denied` running `./hello` | Check you are in the right directory (`pwd`, `ls`), and that `make` finished without errors. |

If something here does not match what you see, read the exact error message first. Chapter 22 and Chapter 23 teach you how to investigate from there.

## A.7 Sources

- Microsoft Learn, WSL: [Install](https://learn.microsoft.com/en-us/windows/wsl/install), [Basic commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands), [Set up a development environment](https://learn.microsoft.com/en-us/windows/wsl/setup/environment), [File systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems), [Troubleshooting](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting), [Compare versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions)
- Visual Studio Code: [Developing in WSL](https://code.visualstudio.com/docs/remote/wsl)
- VirtualBox: [Downloads](https://www.virtualbox.org/wiki/Downloads), [User Manual](https://www.virtualbox.org/manual/UserManual.html)
- Ubuntu: [Download](https://ubuntu.com/download), [Run Ubuntu Desktop in VirtualBox](https://ubuntu.com/tutorials/how-to-run-ubuntu-desktop-on-a-virtual-machine-using-virtualbox)
- UTM and QEMU: [UTM](https://mac.getutm.app/), [UTM documentation](https://docs.getutm.app/), [QEMU system emulation](https://www.qemu.org/docs/master/system/index.html)
