# Chapter 2 — Building the Analysis Workbench

<!-- diagrams: 3 -->

**Prerequisites:** [Chapter 1](../01-what-is-reverse-engineering/README.md) (the investigation loop and the log), Book 1's [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md) (a working Linux shell, under WSL or a virtual machine) and [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugger basics).

**By the end of this chapter you can:**
- Install Ghidra, verify the download, and run it headless on a binary.
- Configure GDB so that its output is what this book shows.
- Say which Linux utilities the book uses, check that you have them, and record their versions.
- Make a disposable environment you can throw away and recreate, and explain why virtualization is *not* a security boundary you can rely on.
- Keep samples, notes and results in a layout that a colleague (or you, in a year) can follow, with the hash, size and build information of every sample recorded.

## 2.1 Why prepare before you have a sample

The first time you are handed an unfamiliar binary is the wrong moment to discover that your debugger asks questions, your decompiler needs a Java you do not have, and you have already run the file once on the machine that holds your photographs. A **workbench** is the set of tools, settings and habits that you prepare in advance, so that when a sample arrives, the only new thing is the sample.

```text
        YOUR MACHINE (host)                         DISPOSABLE ENVIRONMENT (guest VM or container)
   +--------------------------------+            +------------------------------------------------+
   | the book, your notes, Ghidra   |            | samples run HERE, never on the host            |
   | (static analysis of files you  |   copy     |  gdb  strace  ltrace  tshark ...               |
   | copied out of the guest)       | <--------> |  unprivileged user; restricted network         |
   | no samples ever executed       |  one-way   |  a SNAPSHOT you can return to in seconds       |
   +--------------------------------+  per file  +------------------------------------------------+
            keep these apart                           break it, then throw it away
```

This book builds its own samples from source it ships, so **nothing in Chapters 1 to 18 is dangerous**: the "hostile file" is one of the book's own programs. The habits are the same ones you will need for software you did not write, and Chapter 2 is where they start, so that they are habits by the time they matter. §2.8 lists them.

## 2.2 Ghidra

**Ghidra** is a software reverse engineering suite released by the U.S. National Security Agency as open source. It has a disassembler, a **decompiler** (which turns machine code back into C-like pseudocode), an analysis engine, a scripting interface and a graphical tool for browsing all of it. The book's primary tool, from Chapter 6. It runs on Linux, Windows and macOS, so the same project can be used on both operating systems of Part IV.

[Appendix B](../../appendices/B-ghidra-installation-and-workflow.md) is the full reference: requirements, installing and verifying, the graphical workflow, shortcuts, headless use, and troubleshooting. Here is the short version, so that you can follow Chapter 2's exercises:

1. Install a **JDK 25** (not a JRE): `sudo apt install openjdk-25-jdk-headless`. Check `javac -version`.
2. Download the release zip from the project's [GitHub Releases](https://github.com/NationalSecurityAgency/ghidra/releases) page, **verify its SHA-256**, and unzip it (no installer; do not extract over an older version).
3. `export GHIDRA_INSTALL_DIR=<the directory you unzipped>` (and put the line in `~/.bashrc`).

The shipped documentation says Ghidra 12.2 needs "Java 25 64-bit Runtime and Development Kit (JDK)". I learned what that means by getting it wrong: the machine this book was written on had a Java 25 *runtime* and a JDK 21, and `analyzeHeadless` stopped at once with `ERROR: Unable to prompt user for JDK path, no TTY detected.` The launcher found a `java`, could not find a JDK of the right version, wanted to ask me where one was, and had no terminal to ask on. The fix was one package. (Appendix B §B.7 lists this and the other failures.)

### Headless: Ghidra without a window

Ghidra's graphical tool needs a desktop. For an automated, repeatable, testable workflow, it also has a **headless analyzer**, `support/analyzeHeadless`, which imports a program, analyzes it, runs scripts you name, and exits. The book's tests use it, and so can you, on a server or in a plain terminal. Book 2 supplies a small helper, [`book_002/tools/ghidra.sh`](../../tools/ghidra.sh), with three commands, built on three scripts in [`book_002/tools/ghidra-scripts/`](../../tools/ghidra-scripts/):

| Command | Prints |
|---|---|
| `ghidra.sh BINARY functions` | every function Ghidra found: address, size in bytes, name |
| `ghidra.sh BINARY decompile NAME` | the decompiler's pseudocode for one function (a name, or an address like `0x401136`) |
| `ghidra.sh BINARY strings` | every string Ghidra defined, with its address |

What happens when you run it:

```text
   ghidra.sh BINARY functions
        |
        v
   analyzeHeadless  <temp dir>  p  -import BINARY  -postScript ReListFunctions.java  -deleteProject
        |                                |                        |
        |  1. create a throw-away        |  2. identify the       |  4. run the script: it walks
        |     project in a temp dir      |     format, import,    |     the program's functions and
        |                                |     auto-analyze       |     prints one line per function
        v                                v                        v
   a Ghidra project  ------------>  a program in it  ------>  println output  ---> filtered, printed
                                                                                     (the project is deleted)
```

Run it on Chapter 1's sample (the Makefile of this chapter builds it for you):

<!-- run: ../../tools/ghidra.sh ../01-what-is-reverse-engineering/hello-secret functions | grep -E ' (main|puts|strcmp)$' -->
```console
$ ghidra.sh hello-secret functions | grep -E ' (main|puts|strcmp)$'
00401030     6 puts
00401040     6 strcmp
00401136   100 main
00405008     1 puts
00405010     1 strcmp
```

Ghidra found `main` at `0x401136`, 100 bytes long: the very address and (it is the span from `push rbp` to `ret`) the very function you read in Chapter 1 with `objdump`. It also lists `puts` and `strcmp` twice: once as the small stubs in the program's **PLT** at `0x401030` and `0x401040` (6 bytes each: these are what `call strcmp@plt` jumps to), and once as the 1-byte **imported** symbols at `0x405008` and `0x405010` (the slots the dynamic linker fills in). Chapter 17 explains both. Now the decompiler:

<!-- run: ../../tools/ghidra.sh ../01-what-is-reverse-engineering/hello-secret decompile main | grep -E 'strcmp|puts' -->
```console
$ ghidra.sh hello-secret decompile main | grep -E 'strcmp|puts'
    iVar1 = strcmp(*(char **)(param_2 + 8),"open-sesame");
      puts("The door opens.");
      puts("The door stays shut.");
    puts("usage: hello-secret PASSPHRASE");
```

That is Chapter 1's investigation, in four lines, with no reading of assembly: the argument `*(param_2 + 8)` (that is `argv[1]`: 8 bytes past the start of `argv`) is compared with `"open-sesame"` and the three outcomes print three messages. And the variable names `param_1`, `param_2` and `iVar1` are **Ghidra's guesses**: nothing in the binary says what the author called them. The decompiler output is a *hypothesis* about the code (Appendix B §B.5), and Chapter 8 is about checking it.

A last thing to see: what Ghidra can do when the symbols are gone. The Makefile also builds `hello-secret-stripped`, a copy that has been through `strip` (Chapter 3 explains it):

<!-- run: ../../tools/ghidra.sh ../01-what-is-reverse-engineering/hello-secret-stripped functions | grep -E ' (entry|FUN_00401136)$' -->
```console
$ ghidra.sh hello-secret-stripped functions | grep -E ' (entry|FUN_00401136)$'
00401050    38 entry
00401136   100 FUN_00401136
```

`main` is now `FUN_00401136`: the **name** is gone, the **function** is not. Ghidra still found it, at the same address with the same size, and the decompilation (`ghidra.sh hello-secret-stripped decompile 0x401136`) is the same code under the new name. Naming things is your job, and the investigation log is where you record what you decided each function is.

## 2.3 GDB

You met GDB in Chapter 1 and in Book 1's debugging chapters (the book uses GDB for Book 2; LLDB equivalents are in Book 1's Appendix E). Three settings make its output match this book's, and one avoids an annoyance:

<!-- listing: book2.gdbinit:3-7 -->
```text
set disassembly-flavor intel
set pagination off
set confirm off
set print pretty on
set debuginfod enabled off
```

`disassembly-flavor intel` is the notation of the whole series (Book 1's choice: destination first). `pagination off` and `confirm off` stop GDB from pausing for a key or a "yes", which matters in scripts and in `-batch` runs. `print pretty on` lays out structures one field per line (Chapter 12 needs it). `debuginfod enabled off` stops Ubuntu's GDB from asking whether to download debugging information from a server every time it meets a library: reasonable for development, wrong for an analysis where you do not want your machine talking to the network. (Chapter 9 returns to *debug symbols*.)

Install the file as `~/.gdbinit`, or load it for one session with `gdb -x`. To check:

<!-- run: gdb -q -batch -x book2.gdbinit -ex 'show disassembly-flavor' 2>&1 | tail -1 -->
```console
$ gdb -q -batch -x book2.gdbinit -ex 'show disassembly-flavor'
The disassembly flavor is "intel".
```

> **Look it up.** The GDB manual, [*Sourceware GDB Documentation*](https://sourceware.org/gdb/documentation/), describes every `set` command; `help set` and `show` inside GDB print the same thing. Later chapters add commands as they need them.

## 2.4 The supporting utilities

Everything below is installed by one `apt` command on Ubuntu (the book's platform, including under WSL; see Book 1's Appendix A). The ones in the first group you will use from Chapter 3 on.

| Tool | Package | What it does in this book |
|---|---|---|
| `file`, `strings`, `readelf`, `objdump`, `nm`, `ar` | `file`, `binutils` | identify a file; print its text; inspect headers, symbols, disassembly, archives (Chapters 3, 4, 15) |
| `xxd`, `od`, `hexdump` | `xxd`, `bsdextrautils` (`od` is in the base system) | look at the raw bytes of a file (Chapter 3 onward) |
| `gdb` | `gdb` | the debugger (Chapter 9) |
| `strace`, `ltrace` | `strace`, `ltrace` | trace system calls and library calls |
| `tshark`, `tcpdump` | `tshark`, `tcpdump` | capture and read network traffic (Chapter 25) |
| `binwalk`, `upx` | `binwalk`, `upx-ucl` | find embedded files and firmware images; pack and unpack executables (Chapters 3 and 26) |
| `patchelf` | `patchelf` | change an ELF file's dynamic-loader settings (Chapter 17) |
| `qemu-img`, `qemu-system-*` | `qemu-utils`, `qemu-system-x86` | disk images and virtual machines |
| `gcc`, `clang`, `make`, `python3` | `gcc`, `clang`, `make`, `python3` | build the samples and the tests |

You do not need to memorize this. The script [`check_workbench.sh`](check_workbench.sh) reports what is installed, with versions, and its exit status says whether the **required** tools are there. Here is its output on the machine this book was written on (yours will have different version numbers; what matters is the `ok`):

```console
$ ./check_workbench.sh
Command-line tools (required)
  ok       gdb        GNU gdb (Ubuntu 17.1-2ubuntu1) 17.1
  ok       objdump    GNU objdump (GNU Binutils for Ubuntu) 2.46
  ok       readelf    GNU readelf (GNU Binutils for Ubuntu) 2.46
  ...
Ghidra (required)
  ok       ghidra     12.2 (/path/to/ghidra), needs JDK 25 or later
  ok       jdk        javac 25
Optional tools (later chapters)
  ok       tshark     TShark (Wireshark) 4.6.4.
  ...
```

(Abridged. The version numbers are not pinned by this book's tests because they are a property of *your* machine; the script's job is to **record** them.)

## 2.5 A Linux environment you can throw away

You need two kinds of Linux. One is the machine you set up in Book 1 and use for development. The other is a place to run less trustworthy programs, which you can **snapshot** before an experiment and **restore** after it. Here are the options, with an honest note about which I tested:

| Option | How you snapshot and restore | Tested here? |
|---|---|---|
| **A disk image with an overlay** (QEMU) | The base image never changes; a throw-away *overlay* file stores every write; deleting it restores the base. This is the mechanism under most VM snapshots. §2.6. | **Yes**, with `qemu-img` and `qemu-io` |
| **VirtualBox** | `VBoxManage snapshot VMNAME take NAME` and `VBoxManage snapshot VMNAME restore NAME`, or the Snapshots tab ([VirtualBox User Manual](https://www.virtualbox.org/manual/), chapter "Snapshots") | No: no VirtualBox here |
| **WSL 2** (Windows) | `wsl --export DISTRO FILE.tar` saves a copy; `wsl --import NAME DIR FILE.tar` makes a new, independent instance; `wsl --unregister NAME` deletes one ([Microsoft Learn, basic WSL commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands)) | No: no Windows here |
| **UTM** (Apple silicon) | clone the virtual machine before an experiment, or use its snapshot feature ([UTM documentation](https://docs.getutm.app/)) | No: no macOS here |

For the first row, the whole idea fits in a script:

<!-- run: ./snapshot-demo.sh -->
```console
$ ./snapshot-demo.sh
base image sha256 (first 12):        30e14955ebf1
overlay: qcow2, backing file base.img
after 4 KiB written through the overlay: 30e14955ebf1  (base untouched)
the overlay reads back the new data:     read 4096/4096 bytes
after deleting the overlay:              30e14955ebf1  (the same base)
```

```text
   what the guest sees           what is stored
   +------------------+          +--------------------+     read-only: never written
   |  the "disk"      |  reads   |  base.img          |<----------------------------+
   |  (1 MiB)         | -------> +--------------------+                              |
   |                  |  writes  |  overlay.qcow2     |  holds only the blocks that  |
   |                  | -------> |  (throw-away)      |  were written; unwritten     |
   +------------------+          +--------------------+  blocks are read from base --+
                                  delete it  =>  back to the base, byte for byte
```

A 1 MiB "disk" (`base.img`); an overlay on top of it; 4 KiB written *through* the overlay; the hash of the base is the same before and after; the overlay returns the data it was given; and when the overlay is deleted, the base is exactly as it was. A virtual machine does this with a real disk: install the system once, make a base, and start every experiment on a fresh overlay. The script uses only `qemu-img` and `qemu-io`; nothing in it boots a machine. (Whether the guest it would run is *safe* is a different question, §2.8.)

## 2.6 A Windows machine

Part IV investigates Windows programs *on Windows*, because the answers depend on the real loader, the real system libraries and the real debugger. Wine is useful for quick compatibility experiments and is not a substitute. You will need a **Windows virtual machine** for Chapters 19 to 23 and for Project 3. Preparing it is Chapter 19's first section: the debugging tools (WinDbg, the Sysinternals suite, and Windows SDK debugging tools) and the same snapshot habits. **I could not test any of Part IV in this book's development environment** (there is no Windows machine in it), and the chapters say so, and mark every statement about Windows behaviour that comes from documentation rather than from a run. Until then, nothing in this book requires Windows.

## 2.7 Samples, notes, results

A reverse-engineering project produces files: the sample, your notes, the tool outputs, scripts. Keep them in a layout where each investigation is one directory, and the sample is never mixed with what you derived from it:

```text
case-0001-hello-secret/
  sample/            the file as you received it. Read-only (chmod a-w). Never edited.
    hello-secret
  notes/
    log.md           the investigation log of Chapter 1: one entry per experiment
    findings.md      what the log supports, and nothing more
  out/               everything a tool printed: ghidra function lists, objdump, ltrace
    functions.txt
  work/              copies you modify: a patched file, a stripped version, a test input
```

Three rules: the **sample directory is read-only** (so that a mistake cannot alter the evidence); every file in `out/` is something a command produced, and the command is written in the log (so it can be reproduced); and nothing in `notes/` claims more than the log supports (Chapter 1's "findings" section).

## 2.8 Safe analysis

Everything above is about convenience. These habits are about safety, and they apply from the first sample you did not build yourself:

1. **Run unknown code only in a disposable environment** (§2.5): a VM or an overlay you can discard. Not on the machine that holds your files or credentials.
2. **Snapshot before each experiment**, and restore after. An analysis that changes the machine is an analysis you cannot repeat.
3. **Restrict the network.** Disconnect the guest, or give it a host-only network, unless the investigation *is* the network traffic (Chapter 25), and then capture it deliberately. A program you are studying must not be able to reach your other machines or the internet unobserved.
4. **Use an unprivileged account** for running samples, not root and not an account in the `sudo` group. A sample can then do less damage and `strace` or `gdb` need no special privileges to watch it (a process you own).
5. **Keep the analysis environment separate** from your personal one: separate user, separate VM, no shared folders that the guest can write to, no clipboard sharing unless you need it.
6. **Virtualization is not an absolute security boundary.** Hypervisors have had vulnerabilities that let guest code reach the host, and a hostile program that knows it is in a VM can behave differently (or try). A VM greatly reduces the risk; it does not remove it. For the highest-risk work, use a machine you can wipe, with nothing on it that you need.
7. **Record what you did** (hash, tool versions, steps). It is both your reproducibility and your account of what you touched.

**Two further notes.** *Static* analysis with Ghidra is the safest first step, because nothing executes: but Ghidra itself is a program parsing hostile data, and parsers have bugs, so even static analysis belongs on the analysis machine for hostile samples. And *this book's* samples are harmless by construction (the source is in the repository, and they touch only files created by their own chapter's scripts): the habits above are practice for the day they are not.

## 2.9 Recording versions, hashes and build information

A finding about "the hello-secret binary" means nothing a year later unless you know *which* binary and *which* tools. Record, at the top of every log:

- the sample's **SHA-256 hash** and size (two files with the same name can differ; the hash cannot lie about identity);
- its **type**, as `file` reports it;
- **when** you recorded it;
- the **versions** of the tools that will make the claims.

[`record-sample.sh`](record-sample.sh) prints exactly that, ready to paste into the log. Run on Chapter 1's source file:

```console
$ ./record-sample.sh ../01-what-is-reverse-engineering/samples/hello_secret.c
file:     hello_secret.c
sha256:   c48c43d09266b5a837128e88a94f347962d37455613cf63f1b0b37c4a707f47a
size:     517 bytes
type:     C source, ASCII text
recorded: 2026-11-17T06:27Z
tools:    GNU gdb (Ubuntu 17.1-2ubuntu1) 17.1; GNU objdump (GNU Binutils for Ubuntu) 2.46; file-5.46
```

(The time and the tool versions are those of the machine and the moment: they are the point.)

### How the book's samples are built, and why the versions are pinned

You can only compare your results with the book's if you have the **same binary**. A compiler may produce different code from the same source in a different version (a new optimization, a different default for position independence or stack protection), and a different binary means different addresses, different instructions, and different Ghidra output. So the Makefile of every sample states its compiler flags, and the book states the compiler it was built with. Chapter 1's Makefile:

<!-- listing: ../01-what-is-reverse-engineering/Makefile:2-5 -->
```make
CC := gcc
# Pinned build: gcc 15.2 on Ubuntu 26.04. Not position independent, no stack protector, no CET markers, no unwind tables:
# the simplest binary gcc will make, so the first investigation shows the idea and not the compiler's extras (Chapter 7 puts them back).
CFLAGS := -O0 -no-pie -fno-pie -fcf-protection=none -fno-stack-protector -fno-asynchronous-unwind-tables
```

and the compiler it was tested with: <!-- expect: gcc --version | head -1 => gcc (Ubuntu 15.2.0-16ubuntu1) 15.2.0 -->`gcc (Ubuntu 15.2.0-16ubuntu1) 15.2.0`. If your `gcc --version` is different, your binary may be too. That is not an error: it is the first lesson of Chapter 7, and the tests of this book check the addresses and byte counts they quote against the compiler above, and will tell the author when a new compiler changes one.

## 2.10 Guided exercises

Solutions: [`book_002/exercises/solutions/ch02/`](../../exercises/solutions/ch02/), checked by `check_ch02.py`.

1. **Check your workbench.** Run `./check_workbench.sh`. Fix anything marked `MISSING` (required) and note the versions of what you have. What does the script print if `ltrace` is not on the `PATH`? (Test it with `PATH` changed for one command.)
2. **Headless, stripped.** Run `ghidra.sh hello-secret-stripped functions` and compare with the unstripped list. Which functions lost their names, which kept them, and why do the imported ones (`puts`, `strcmp`, `__libc_start_main`) keep theirs?
3. **Decompile without the name.** Decompile the stripped program's `main` by address (`0x401136`). Find the call to `strcmp` and the passphrase. Does the decompiled code differ from the unstripped one apart from the name?
4. **Make GDB yours.** Add `set print elements 64` to a copy of `book2.gdbinit`, load it, and check with `show print elements`. What does the setting do, and where in the GDB manual did you find that?
5. **A disposable disk.** Run `snapshot-demo.sh`. Then change it (in a copy) to write 8 KiB at offset 4096 and show that the base hash is still the same. Why does the overlay file have a size larger than the 4 KiB you wrote?
6. **Record two samples.** Use `record-sample.sh` on `hello-secret` and `hello-vault`. Copy `hello-secret` to `copy`, append one byte (`printf x >> copy`) and record it: what changed, and which of the recorded fields would tell you the file is not the original?

## 2.11 Independent challenge

Write `new-case.sh NAME SAMPLE`: it creates the case directory layout of §2.7 (`sample/` containing a read-only copy of SAMPLE, `notes/`, `out/`, `work/`), writes a `notes/log.md` from Chapter 1's template with the header filled in (the output of `record-sample.sh`), runs `ghidra.sh` to write `out/functions.txt` and `out/strings.txt`, and prints the directory it created. It must refuse to overwrite an existing case, and fail with a clear message if SAMPLE does not exist. Test it on `hello-secret` and on `hello-vault`.

## 2.12 Documentation exercise

Open the documentation **inside your Ghidra installation**: `GettingStarted.md` and `support/analyzeHeadlessREADME.html`. Find: **(a)** the minimum Java version, and what kind of Java (runtime or development kit); **(b)** what `-deleteProject` does, and what `-overwrite` does; **(c)** which option limits how long analysis may run on one file. Then verify (b) by experiment on `hello-secret`: run `analyzeHeadless` into a project directory *without* `-deleteProject` twice. What happens the second time, and what does `-overwrite` change?

## 2.13 Summary

- A **workbench** is prepared before the sample arrives: tools, settings, an environment you can discard, and habits.
- **Ghidra** 12.2 needs a **JDK 25** (a runtime is not enough); download, verify the SHA-256, unzip. `ghidra.sh BINARY functions|decompile NAME|strings` runs it headless. On a stripped binary Ghidra loses the *names* but finds the same functions.
- **GDB** is set up with `book2.gdbinit` (Intel syntax, no pagination or prompts, debuginfod off).
- `check_workbench.sh` reports the tools and versions; **record** the hash, size, type, date and tool versions of every sample (`record-sample.sh`).
- A **snapshot** is an overlay over a base: writes go to the overlay, deleting it restores the base. Tested here with `qemu-img` and `qemu-io`; the VirtualBox, WSL and UTM commands are from their documentation and were not run.
- Keep the **sample read-only** and separate from notes and outputs. **Virtualization is not an absolute security boundary.**
- Part IV needs a Windows VM that was not available while this book was written.

## 2.14 Carry forward

Chapter 3 begins the real work: given only a file, say what kind of executable it is. You will use `file`, `readelf`, `xxd` and the headers, and you will put the stripped binary of this chapter next to the unstripped one and find out exactly what `strip` removed.
