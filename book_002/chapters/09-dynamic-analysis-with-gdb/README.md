# Chapter 9 — Dynamic Analysis with GDB

<!-- diagrams: 4 -->

**Prerequisites:** [Chapter 8](../08-static-analysis/README.md) (this chapter tests its findings), [Chapter 4](../04-reading-disassembly/README.md) (reading disassembly), and from Book 1 the debugger chapter ([Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md)) and [Book 1's Appendix C](../../../book_001/appendices/C-registers-flags-abi.md) for the calling convention. The GDB settings of [Chapter 2](../02-building-the-analysis-workbench/README.md) (`book2.gdbinit`) are assumed.

**By the end of this chapter you can:**
- Start a program under GDB stopped at its first instruction, find where it was loaded, and turn an address from a static tool (a file address, or Ghidra's) into the address in the running process.
- Put breakpoints and watchpoints in a program that has no names, read the arguments of a function from the registers, and decode what you find (strings, structures, socket addresses).
- Stop on system calls with `catch syscall`, and on a change to memory with a watchpoint.
- Turn a debugging session into a **script** that prints a transcript, so that an observation can be repeated, checked and shared.
- Save a stopped process as a core file and ask it questions afterwards; step backwards in a small region with `record`.
- Test a static hypothesis by running the program, say whether it was confirmed, and see how a program notices a debugger and how to answer it.

**Dynamic analysis** is the study of a program *while it runs*. [Chapter 8](../08-static-analysis/README.md) ended with predictions; this chapter is the *test* and *document* half of the loop of [Chapter 1](../01-what-is-reverse-engineering/README.md). A static view shows every path; a run shows the **one that was taken, with the real data**. The two are complementary, and the strongest statement an investigator can make is one that both support: "the code at this address does X (static), and when run with Y it did X (dynamic)".

> **How this chapter was checked.** Every session shown is a GDB **batch** run of a script in `gdb/`, through `gdbb.sh`, which applies the book's settings and removes GDB's start-up messages (they differ between machines). The output under each command is what that command printed here, and `make test` runs them all again and compares. GDB 17.1 on Ubuntu 26.04, with address-space randomization **off**, which is GDB's default: the process addresses are the same on every run, and that is what lets them appear in print. GDB's behaviour with *your* libc and kernel may differ in lines that mention the C library; the chapter keeps those out of its pinned output, and says where.

## 9.1 From a hypothesis to an experiment

A hypothesis is only useful if running the program can **disagree** with it. [Chapter 8's findings file](../08-static-analysis/findings-curl.md) is a list of them: *`0x10dda0` is `main`; `0x11e5b0` prints the version text; `0x11de40` parses the command line and calls `0x119410` for each option; `0x122550` does the work for a whole run.* Each can be tested by a breakpoint: it is hit, or not, and with these arguments, or not.

The method of this chapter is always the same three steps. **Say what you expect to see** ("a breakpoint at `0x119410` is hit once per option, with the option text in `rdi`"). **Run the experiment** (a script). **Compare, and record** the result, whichever way it went. We run the experiments as **batch scripts**, not typed interactively, for one reason: a script is a *transcript you can reproduce*. An interactive session is gone when you close the terminal; a script, and the output it printed, is evidence.

```text
   static finding (Chapter 8)          experiment (this chapter)               result
   --------------------------          -------------------------               ------
   0x1012e9 compares two records   ->  break there; print both arguments   ->  grace 97 against linus 78
   0x113350 is the write callback  ->  break there; print its arguments   ->  19 bytes: the downloaded page
   0x11e5b0 prints the version     ->  break there; run with and without   ->  hit 1 time; hit 0 times
                                           --version
```

## 9.2 Starting a program, and where it was loaded

`gdb` can start a program and stop it before its first instruction: `starti`. That is the right start for a position-independent program, because the load address is chosen when the process is created and everything addresses itself from it. Three kinds of address now matter, and confusing them is the commonest error in this chapter:

```text
                       file address       Ghidra address        process address (under GDB)
   tally-stripped main:     0x12f4            0x1012f4              0x5555555552f4
   curl-stripped   main:     0xdda0            0x10dda0              0x555555561da0
                               |                  |                      |
                  what objdump, nm      the file address        the file address plus the
                  and readelf print     + 0x100000              load address 0x555555554000
```

Everything the static tools say is a file address, or Ghidra's. To use it in GDB, add the **load address**: the address at which the first page of the file appears in the process. `base.gdb` (a few lines of Python, in the chapter directory) finds it in the process's memory map and stores it in `$base`:

<!-- listing: gdb/s1-main.gdb -->
```gdb
# s1-main.gdb - where was the program loaded, and what does main receive? (tally-stripped; Chapter 8 found main at file address 0x12f4)
starti
source base.gdb
printf "the program's file is loaded at %#lx\n", $base
printf "main (file address 0x12f4) is at %#lx in the process\n", $base + 0x12f4
break *($base + 0x12f4)
continue
printf "argc = %d\n", $edi
printf "argv[1] = %s\n", *(char **)($rsi + 8)
printf "argv[2] = %s\n", *(char **)($rsi + 16)
x/3i $pc
```

The script starts `tally-stripped` stopped at its first instruction, sets `$base`, puts a breakpoint at Chapter 8's file address for `main` (`$base + 0x12f4`), runs to it, and prints what `main` was given. Run with two arguments:

<!-- run: ./gdbb.sh gdb/s1-main.gdb out/tally-stripped -q ../08-static-analysis/samples/scores.txt -->
```console
$ ./gdbb.sh gdb/s1-main.gdb out/tally-stripped -q ../08-static-analysis/samples/scores.txt
the program's file is loaded at 0x555555554000
main (file address 0x12f4) is at 0x5555555552f4 in the process
Breakpoint 1 at 0x5555555552f4
Breakpoint 1, 0x00005555555552f4 in ?? ()
argc = 3
argv[1] = -q
argv[2] = ../08-static-analysis/samples/scores.txt
=> 0x5555555552f4:	endbr64
   0x5555555552f8:	push   r15
   0x5555555552fa:	push   r14
```

The load address is `0x555555554000`: under GDB, with randomization off, the first position-independent program in a process is always put there. (Outside GDB, with randomization on, it is different on every run, which is why you never copy a process address from one run to the next: you compute it from `$base`.) `main` is at `0x5555555552f4`, which is the file address `0x12f4` plus the base. The breakpoint is hit **once**, `argc` (in `edi`, the first argument) is **3** (the program name and the two arguments), and `argv[1]` and `argv[2]` are the arguments, read through the pointer in `rsi`: the second argument of `main` ([Appendix C](../../../book_001/appendices/C-registers-flags-abi.md)). That agrees with Chapter 8's hypothesis that the instruction at `0x12f4` is `main`: a function that receives `argc` and `argv` in the first two argument registers, and is called once. The first instruction is `endbr64`, the compiler's marker ([Chapter 7](../07-recognizing-compiler-output/README.md)).

## 9.3 Breakpoints in code that has no names

A stripped program has no symbol for GDB to put a breakpoint on, so `break main` fails. A **breakpoint by address**, `break *ADDRESS`, does not need one. (The `*` means "this address" and not "this line".) Chapter 8 found the comparison function used by `qsort` at file address `0x12e9`. We stop there and look at what it is given: the two elements to compare, whose layout we deduced (a 24-byte name and an `int` at offset 24):

<!-- listing: gdb/s2-compare.gdb -->
```gdb
# s2-compare.gdb - the comparison function Chapter 8 found at file address 0x12e9: watch it work, one instruction at a time.
starti
source base.gdb
break *($base + 0x12e9)
continue
printf "by_score(%s %d, %s %d)\n", (char *)$rdi, *(int *)($rdi + 24), (char *)$rsi, *(int *)($rsi + 24)
stepi
stepi
x/i $pc
printf "eax = %d\n", $eax
stepi
x/i $pc
printf "eax = %d  (the value returned)\n", $eax
```

<!-- run: ./gdbb.sh gdb/s2-compare.gdb out/tally-stripped -q ../08-static-analysis/samples/scores.txt -->
```console
$ ./gdbb.sh gdb/s2-compare.gdb out/tally-stripped -q ../08-static-analysis/samples/scores.txt
Breakpoint 1 at 0x5555555552e9
Breakpoint 1, 0x00005555555552e9 in ?? ()
by_score(grace 97, linus 78)
0x00005555555552ed in ?? ()
0x00005555555552f0 in ?? ()
=> 0x5555555552f0:	sub    eax,DWORD PTR [rdi+0x18]
eax = 78
0x00005555555552f3 in ?? ()
=> 0x5555555552f3:	ret
eax = -19  (the value returned)
```

The hypothesis of Chapter 8 is **confirmed** twice. First, the arguments in `rdi` and `rsi` are pointers to records that begin with a name and have a number at offset 24: `by_score(grace 97, linus 78)`. Second, the three instructions that follow compute the difference: after the second `stepi` the load `mov eax, [rsi+0x18]` has put `78` in `eax`, and after the `sub` the result is `78 - 97 = -19`, the value left in `eax` as the function returns. Look at what `qsort` did with it: `-19` means "the first argument sorts *after* the second", which is why `grace` and `linus` are exchanged and the list ends up with the highest score first.

`stepi` executes **one instruction** and stops (`nexti` does the same but steps over a call). Each stop prints the address with `?? ()` after it, because there is no symbol: that is the debugger telling you what the file does not.

A few things to know about breakpoints, all of which the experiments above used:

- A **software breakpoint** (`break`) replaces the first byte of the instruction with `int3` (`0xcc`) while the process runs, and GDB puts the original back when you look. A **hardware** breakpoint or watchpoint uses the processor's debug registers: there are only four of them, and they cost nothing.
- `tbreak` makes a one-shot breakpoint. `info breakpoints` lists them with their **hit counts**, which is itself an experiment: §9.10 uses the counts to test three hypotheses at once.
- `break *ADDRESS if CONDITION` stops only when a condition on registers or memory holds, for example `if $rdi == 3`.
- A breakpoint on a **library function** works by name even in a stripped program, because the dynamic symbols stay (Chapter 3): `break puts` or `break getenv`. Before the program has started, GDB can only say the library is not loaded; `starti` (or `set breakpoint pending on`) deals with it.

## 9.4 Registers, memory, and the stack

Everything GDB shows is registers and memory, and the System V convention ([Book 1, Appendix C](../../../book_001/appendices/C-registers-flags-abi.md)) says which register is which argument: `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, then the stack; the return value is in `rax`. In §9.2 and §9.3 we used `$rdi` and `$rsi`; `info registers` shows them all, `p $rax` one. Memory is read with `x/FORMAT ADDRESS` (`x/s` a string, `x/4gx` four 8-byte words in hex, `x/3i` three instructions) and with `printf` or `p` with a C-like cast, `*(int *)($rdi + 24)`.

The **stack** is where a function keeps what it must remember across the calls it makes. Stopped at `by_score`, the stack looks like this (the frames above are the ones that called it):

```text
   higher addresses
   +---------------------------------+
   | main's frame: the array of      |   28 bytes per record, 6 records: the list qsort is sorting
   | 28-byte records, line buffer... |
   +---------------------------------+
   | the C library's qsort frames    |   (a merge sort here: it calls by_score for each comparison)
   +---------------------------------+
   | return address into qsort       |   <-- $rsp points here when by_score has just been entered
   +---------------------------------+
   lower addresses  (by_score has no frame of its own: it is 11 bytes, a leaf, and needs no stack)
```

`bt` (backtrace) walks that chain; on a stripped program it names the library frames it knows and prints `?? ()` for the rest. We do not pin its output in this book, because the library frames' names and source lines depend on which C library and which debug-information packages are installed: try `bt 2` at the breakpoint of §9.3 and see what your machine says.

## 9.5 Watchpoints: who changes this?

A **breakpoint** asks "when does execution reach here?" A **watchpoint** asks "when does this *memory* change?" The second is the right question when the program computes something wrong, or when a value changes and you do not know which code did it. The lab is `balance`, a small account simulator; its source is withheld, and it is built without position independence so the address of its global variable is the same in the file and in the process. In the **data section** of the file there is a 4-byte value that starts as 1000 (a candidate for a starting balance, in decimal, since 1000 is `0x3e8`):

<!-- run: objdump -s -j .data out/balance-stripped | tail -2 -->
```console
$ objdump -s -j .data out/balance-stripped | tail -2
 404008 00000000 00000000 00000000 00000000  ................
 404018 e8030000                             ....
```

The `e8 03 00 00` at `0x404018` is 1000 in little-endian bytes ([Book 1, Chapter 3](../../../book_001/chapters/03-numbers-and-bits/README.md)). `watch *(int *)0x404018` stops whenever the program writes to those four bytes, and `commands` says what to do at each stop:

<!-- listing: gdb/s3-watch.gdb -->
```gdb
# s3-watch.gdb - who changes the balance? The global is at 0x404018 (balance-stripped is not position independent).
starti
watch *(int *)0x404018
commands
  silent
  printf "balance is now %d (the instruction before %#lx changed it)\n", *(int *)0x404018, $pc
  continue
end
continue
```

<!-- run: ./gdbb.sh gdb/s3-watch.gdb out/balance-stripped -->
```console
$ ./gdbb.sh gdb/s3-watch.gdb out/balance-stripped
Hardware watchpoint 1: *(int *)0x404018
balance is now 1500 (the instruction before 0x401152 changed it)
balance is now 1300 (the instruction before 0x40116f changed it)
balance is now 1295 (the instruction before 0x4011a5 changed it)
balance is now 2295 (the instruction before 0x401152 changed it)
balance is now 2245 (the instruction before 0x40116f changed it)
final balance: 2245 (after 3 months)
```

Five changes. The program's last line says what it believes (`final balance: 2245 (after 3 months)`), and the transcript shows the steps. Which code does each? The hardware watchpoint reports *after* the instruction has run, so the address printed is the instruction that **follows** the write. To name the functions we use the unstripped build, which is the answer key:

<!-- run: python3 -I whichfunc.py out/balance 0x401152 0x40116f 0x4011a5 -->
```console
$ python3 -I whichfunc.py out/balance 0x401152 0x40116f 0x4011a5
0x401152: deposit
0x40116f: withdraw
0x4011a5: month_end
```

The first and fourth changes are `deposit` (`+500`, `+1000`); the second and fifth are `withdraw` (`-200`, `-50`); and the third is **`month_end`**, which is called three times but changes the balance **once, by 5**: `1300 → 1295`. A function nobody asked to change the balance did. (In the source the cause is an `if (balance < 2000) balance -= 5;`, a fee that applies only to small balances, so on the other two calls the balance was already above the limit.) A static look would have shown the same subtraction; the watchpoint showed it **happen**, once, with the value it acted on.

## 9.6 System calls: `catch syscall`

Chapter 8 predicted from the imports that curl can open a network connection. The most direct test is to stop at the moment it asks the kernel to. `catch syscall NAME` stops the program at **every** entry to, and every return from, the named system call:

```text
   program               kernel                                   what GDB shows
   -------               ------                                   --------------
   syscall(connect, ...) ---> [entry]  rax = -38 (ENOSYS)         stop 1: the arguments are in rdi, rsi, rdx
                              ... does the work ...
   result in rax         <--- [return] rax = 0, or -errno         stop 2: the result is in rax
```

At the entry the kernel's convention has already put `-38` in `rax`, which is how a script tells entries from returns. For `connect(fd, address, length)` the second argument is a **`struct sockaddr`**: two bytes of family, then (for an IPv4 address) two bytes of port in network order (big-endian) and four bytes of address:

<!-- listing: gdb/s4-connect.gdb -->
```gdb
# s4-connect.gdb - every connect() curl makes, decoded. catch syscall stops twice per call (entry and return); at the
# entry the kernel's convention has put -ENOSYS (-38) in rax, which is how the condition picks the entries.
catch syscall connect
condition 1 $rax == -38
commands
  silent
  set $fam = *(unsigned short *)$rsi
  if $fam == 2
    set $port = (*(unsigned char *)($rsi+2) << 8) | *(unsigned char *)($rsi+3)
    set $ip = (unsigned char *)($rsi+4)
    printf "connect: family=%d (AF_INET) port=%d address=%d.%d.%d.%d\n", $fam, $port, $ip[0], $ip[1], $ip[2], $ip[3]
  else
    printf "connect: family=%d (not AF_INET): %s\n", $fam, (char *)($rsi + 2)
  end
  continue
end
run
```

<!-- run: ./labserver.sh ./gdbb.sh gdb/s4-connect.gdb out/curl-stripped -s http://127.0.0.1:18087/hello.txt -->
```console
$ ./labserver.sh ./gdbb.sh gdb/s4-connect.gdb out/curl-stripped -s http://127.0.0.1:18087/hello.txt
Catchpoint 1 (syscall 'connect' [42])
connect: family=1 (not AF_INET): /var/run/nscd/socket
connect: family=1 (not AF_INET): /var/run/nscd/socket
connect: family=2 (AF_INET) port=18087 address=127.0.0.1
hello from the lab
```

(`labserver.sh` serves the chapter's `lab/` directory on `127.0.0.1:18087` for the length of one command, so the port is the same every time: `18087` is `0x46a7`.) The answer is not quite what the imports suggested. The program makes **three** `connect` calls, and only the last is to the network: `family=2` is `AF_INET`, the port is `18087` and the address is `127.0.0.1`, as the URL said. The first two are **not** curl's own: they are to a **Unix-domain socket**, `/var/run/nscd/socket`. This is the C library, asking the name-service cache daemon (`nscd`) whether it can answer a lookup before doing the work itself; curl asked the library to resolve a name (`getaddrinfo`, in Chapter 8's import list) and the library tried that socket first. A debugger sees **every** system call, including the ones a program's author never wrote, and that is one reason a dynamic view corrects a static one. (This part of the transcript depends on the C library: another system may show a different number of attempts or none.)

## 9.7 The case study, feature 5: the write callback

[Chapter 8](../08-static-analysis/README.md) left **feature 5**, the code that receives the data curl downloads, as unfinished business: the callbacks are called through pointers, so the call graph does not reach them. There are two steps: *find* them statically, then *watch* them run.

**Finding.** libcurl lets a program install functions as callbacks through `curl_easy_setopt(handle, OPTION, value)`, and the **option numbers are part of its public interface**, fixed in the header `include/curl/curl.h`: `CURLOPT_WRITEFUNCTION` is 20011 (`0x4e2b`), `CURLOPT_READFUNCTION` 20012 and `CURLOPT_XFERINFOFUNCTION` 20219. A documented constant is a signpost that survives stripping, and it is the same trick as Chapter 8's `qsort` (look at what is passed). The curl tool does not call `curl_easy_setopt` directly but its own helper, so the number is in `edx` and the value in `rcx`:

<!-- run: python3 -I find_setopt.py out/curl-stripped WRITEFUNCTION READFUNCTION XFERINFOFUNCTION -->
```console
$ python3 -I find_setopt.py out/curl-stripped WRITEFUNCTION READFUNCTION XFERINFOFUNCTION
CURLOPT_WRITEFUNCTION (20011): set at 0xe401, callback at 0x13350
CURLOPT_READFUNCTION (20012): set at 0xe437, callback at 0x12e00
CURLOPT_XFERINFOFUNCTION (20219): set at 0xe4d3, callback at 0x12fb0
```

`find_setopt.py` looks for `mov edx, 0x4e2b` and the `lea rcx, [rip+X]` next to it. The write callback is at file address `0x13350` and the read callback at `0x12e00`. Whose functions are those? The answer key (Chapter 8's `keymap.py`) says:

<!-- run: python3 -I ../08-static-analysis/keymap.py 0x13350 0x12e00 0x12fb0 -->
```console
$ python3 -I ../08-static-analysis/keymap.py 0x13350 0x12e00 0x12fb0
0x13350: tool_write_cb (nm: 0x13350, 410 bytes)
0x12e00: tool_read_cb (nm: 0x12e00, 419 bytes)
0x12fb0: tool_readbusy_cb (nm: 0x12fb0, 194 bytes)
```

The first two are what the option names promise. **The third is not**: the function installed under `CURLOPT_XFERINFOFUNCTION` is `tool_readbusy_cb`, not the progress meter's `tool_progress_cb`. An option's *name* tells you what the library intends to call; **what the tool installed there is whatever it chose**, and only the code says. (Chapter 11 returns to recovering interfaces.)

**Watching.** `tool_write_cb(ptr, size, nmemb, userdata)` is libcurl's documented callback shape (`fwrite`'s: a buffer, an element size, a count). We stop at `0x13350` in the stripped program, print the arguments and carry on:

<!-- listing: gdb/s5-callback.gdb -->
```gdb
# s5-callback.gdb - every call of tool_write_cb (file address 0x13350): its arguments are (ptr, size, nmemb, userdata).
starti
source base.gdb
break *($base + 0x13350)
commands
  silent
  printf "tool_write_cb: size=%lu nmemb=%lu, %lu bytes\n", $rsi, $rdx, $rsi * $rdx
  continue
end
continue
```

<!-- run: ./labserver.sh ./gdbb.sh gdb/s5-callback.gdb out/curl-stripped -s -o /dev/null http://127.0.0.1:18087/hello.txt -->
```console
$ ./labserver.sh ./gdbb.sh gdb/s5-callback.gdb out/curl-stripped -s -o /dev/null http://127.0.0.1:18087/hello.txt
Breakpoint 1 at 0x555555567350
tool_write_cb: size=1 nmemb=19, 19 bytes
```

The prediction is **confirmed**: the callback is called **once** for the 19-byte page, with `size=1` and `nmemb=19`. Another page is `big.bin`, 100,000 bytes:

<!-- run: ./labserver.sh ./gdbb.sh gdb/s5-callback.gdb out/curl-stripped -s -o /dev/null http://127.0.0.1:18087/big.bin -->
```console
$ ./labserver.sh ./gdbb.sh gdb/s5-callback.gdb out/curl-stripped -s -o /dev/null http://127.0.0.1:18087/big.bin
Breakpoint 1 at 0x555555567350
tool_write_cb: size=1 nmemb=16384, 16384 bytes
tool_write_cb: size=1 nmemb=16384, 16384 bytes
tool_write_cb: size=1 nmemb=16384, 16384 bytes
tool_write_cb: size=1 nmemb=16384, 16384 bytes
tool_write_cb: size=1 nmemb=16384, 16384 bytes
tool_write_cb: size=1 nmemb=16384, 16384 bytes
tool_write_cb: size=1 nmemb=1696, 1696 bytes
```

Seven calls: six of 16,384 bytes and a last of 1,696, which add up to 100,000. The library hands the tool the data **in chunks of at most 16 KiB**, and the callback is called once per chunk: a fact about the *design* that no amount of reading the callback's own code would give.

## 9.8 The case study, feature 1: watching the parser

Chapter 8's hypothesis H3 says `0x11de40` parses the command line and calls the 18,785-byte `0x119410` for each option. To watch it, GDB's **Python interface** is more convenient than a `commands` block: a subclass of `gdb.Breakpoint` with a `stop` method is called at every hit, can print what it likes, and can return `False` so that the program never stops. It reads strings out of the process with `read_memory`:

<!-- listing: gdb/trace_options.py -->
```python
# trace_options.py - Python in GDB: log every call of curl's per-option function (file address 0x19410) without ever stopping.
# getparameter(flag, nextarg, ...): the option as typed in rdi, the argument that follows it in rsi (0 if there is none).
import gdb
import os
import re


def load_base():
    out = gdb.execute("info proc mappings", to_string=True)
    exe = os.path.realpath(gdb.selected_inferior().progspace.filename)
    starts = [int(m.group(1), 16) for m in re.finditer(r"^\s*(0x[0-9a-f]+)\s+0x[0-9a-f]+\s+0x[0-9a-f]+\s+0x[0-9a-f]+\s+\S+\s+(\S+)\s*$", out, re.M)
              if os.path.realpath(m.group(2)) == exe]
    return min(starts)


def cstr(addr):
    return "(none)" if addr == 0 else gdb.selected_inferior().read_memory(addr, 64).tobytes().split(b"\0")[0].decode()


class OptionBreakpoint(gdb.Breakpoint):
    def stop(self):                       # called at every hit; returning False means "do not stop, carry on"
        flag, nxt = int(gdb.parse_and_eval("$rdi")), int(gdb.parse_and_eval("$rsi"))
        print(f"getparameter: flag={cstr(flag)} next={cstr(nxt)}")
        return False


gdb.execute("starti")
OptionBreakpoint(f"*{load_base() + 0x19410:#x}")
gdb.execute("continue")
```

<!-- run: ./gdbb.sh gdb/trace_options.py out/curl-stripped -s -o /dev/null --max-time 5 file:///etc/hostname -->
```console
$ ./gdbb.sh gdb/trace_options.py out/curl-stripped -s -o /dev/null --max-time 5 file:///etc/hostname
Breakpoint 1 at 0x55555556d410
getparameter: flag=-s next=-o
getparameter: flag=-o next=/dev/null
getparameter: flag=--max-time next=5
getparameter: flag=--url next=file:///etc/hostname
```

Four calls, one per option or argument, **in the order typed**, each with the option text in `rdi` and the argument that follows it in `rsi`. Two details the static view could not show. First, `-s` is given **`-o`** as its "next", which is only the next word on the line: `getparameter` is *offered* the following word with each flag, and decides itself whether the flag takes it (`-s` does not; `-o` does). Second, the **URL** was handed to the same function, as the flag **`--url`**: a bare argument on the command line is treated as if it had been given with `--url`. That is exactly what Chapter 8 guessed from the size of the function ("one case per option") and could not have *seen*.

## 9.9 The case study, feature 8: the version printer, and three hypotheses at once

Hit counts make a breakpoint a **counter**. Three breakpoints, for three of Chapter 8's hypotheses: `main` (H1), `operate` (H4), and the version printer (H2). Each breakpoint is told to print nothing and carry on, and `info breakpoints` at the end reports how many times each was hit:

<!-- listing: gdb/s7-hypotheses.gdb -->
```gdb
# s7-hypotheses.gdb - three breakpoints for three of Chapter 8's hypotheses: H1 main (0x0dda0), H4 operate (0x22550), H2 the version printer (0x1e5b0).
starti
source base.gdb
break *($base + 0xdda0)
break *($base + 0x22550)
break *($base + 0x1e5b0)
commands 1-3
  silent
  continue
end
continue
info breakpoints
```

With `--version`:

<!-- run: ./gdbb.sh gdb/s7-hypotheses.gdb out/curl-stripped --version | grep -E 'already hit|^[0-9]+ ' -->
```console
$ ./gdbb.sh gdb/s7-hypotheses.gdb out/curl-stripped --version | grep -E 'already hit|^[0-9]+ '
1       breakpoint     keep y   0x0000555555561da0
	breakpoint already hit 1 time
2       breakpoint     keep y   0x0000555555576550
	breakpoint already hit 1 time
3       breakpoint     keep y   0x00005555555725b0
	breakpoint already hit 1 time
```

And for an ordinary file transfer:

<!-- run: ./gdbb.sh gdb/s7-hypotheses.gdb out/curl-stripped -s -o /dev/null file:///etc/hostname | grep -E 'already hit|^[0-9]+ ' -->
```console
$ ./gdbb.sh gdb/s7-hypotheses.gdb out/curl-stripped -s -o /dev/null file:///etc/hostname | grep -E 'already hit|^[0-9]+ '
1       breakpoint     keep y   0x0000555555561da0
	breakpoint already hit 1 time
2       breakpoint     keep y   0x0000555555576550
	breakpoint already hit 1 time
3       breakpoint     keep y   0x00005555555725b0
```

The three hypotheses, tested: **H1** (`0x10dda0` is `main`, called once): hit once in each run. **H4** (`0x122550`, which the answer key calls `operate`, runs once per curl process): once in each run. **H2** (`0x11e5b0` prints the version text): hit once with `--version` and **not at all** for a transfer, and the text appears in the output of the first run. All three are confirmed by running the program, and the third is the strongest kind of confirmation: a **difference** between two runs that the hypothesis predicted. (The short option for `--version` is `-V`: exercise 6 asks you to check it with the same script.)

## 9.10 GDB as a scripting tool

Every session in this chapter is a file. Three forms were used, and which to choose depends on what you are writing.

- A **command file** (`-x script.gdb`): GDB commands, one per line, exactly as you would type them. `source base.gdb` includes another. `commands N ... end` attaches commands to a breakpoint, and `silent` as its first line suppresses GDB's own report so that only your `printf` appears.
- **`printf` and convenience variables** (`$base`, `$fam`): the way to produce a clean, parseable transcript. `printf "%s"` takes a pointer and prints the string it points to; `%lu` an unsigned 64-bit value.
- **Python** (`python ... end`, or a `.py` file given to `-x`): the whole GDB is available as the `gdb` module: `gdb.parse_and_eval("$rdi")`, `gdb.selected_inferior().read_memory(addr, n)`, `gdb.Breakpoint`. §9.8 used it for the part a command file does awkwardly: reading a C string and deciding what to do.

Two habits. **Make a transcript every time you would otherwise type a command twice**: a session you can run again is also a session you can change by one line and run again. And **keep the output as evidence**: the transcripts printed in this chapter are what `make test` compares.

## 9.11 Core files and post-mortems

A **core file** is a snapshot of a process's memory and registers. Normally the kernel writes one when a program crashes; here `gcore` does it from inside GDB, at the moment we choose (on a machine like this one, with the Ubuntu crash reporter configured, a crash does not leave a file in the current directory, which is why we ask GDB for it). We stop curl in the write callback, save, and kill the process:

<!-- listing: gdb/s8-core.gdb -->
```gdb
# s8-core.gdb - stop in tool_write_cb, save the process to a core file, and stop the process.
starti
source base.gdb
break *($base + 0x13350)
continue
gcore out/write_cb.core
kill
```

<!-- run: ./labserver.sh ./gdbb.sh gdb/s8-core.gdb out/curl-stripped -s http://127.0.0.1:18087/hello.txt -->
```console
$ ./labserver.sh ./gdbb.sh gdb/s8-core.gdb out/curl-stripped -s http://127.0.0.1:18087/hello.txt
Breakpoint 1 at 0x555555567350
Breakpoint 1, 0x0000555555567350 in ?? ()
Saved corefile out/write_cb.core
```

Now **no process is running**, and GDB can still answer questions about it, because the registers and every page of memory are in the file. The program is named so that GDB can read its code, and the core file after it:

<!-- run: gdb -q -batch -iex 'set debuginfod enabled off' -x gdb/s8-postmortem.gdb out/curl-stripped out/write_cb.core 2>&1 | grep -E '^post-mortem|^data|^the stopped' -->
```console
$ gdb -q -batch -iex 'set debuginfod enabled off' -x gdb/s8-postmortem.gdb out/curl-stripped out/write_cb.core 2>&1 | grep -E '^post-mortem|^data|^the stopped'
post-mortem: size=1 nmemb=19
data: hello from the lab
the stopped instruction is at file address 0x13350
```

The registers are those of the moment of the snapshot (`size=1 nmemb=19`), the memory still contains the page that was about to be written (`hello from the lab`), and the program counter is where we stopped. Post-mortem analysis is the same investigation without a live process: a crash report from someone else's machine is a core file and a copy of the program (see Chapter 15 for the format of the file itself).

## 9.12 Reverse debugging

`record full` makes GDB log every instruction's effects so that it can then run **backwards**: `reverse-stepi`, `reverse-continue`. This is the cure for "I stepped too far". We record only the 11-byte comparison of §9.3, forward from its entry to its `ret`, and then walk back:

<!-- listing: gdb/s10-record.gdb -->
```gdb
# s10-record.gdb - reverse debugging: record from the entry of by_score to its ret, then walk backwards.
starti
source base.gdb
break *($base + 0x12e9)
continue
record full
tbreak *($base + 0x12f3)
continue
printf "at the ret: eax = %d\n", $eax
reverse-stepi
x/i $pc
printf "one instruction earlier: eax = %d\n", $eax
reverse-continue
x/i $pc
record stop
```

<!-- run: ./gdbb.sh gdb/s10-record.gdb out/tally-stripped -q ../08-static-analysis/samples/scores.txt -->
```console
$ ./gdbb.sh gdb/s10-record.gdb out/tally-stripped -q ../08-static-analysis/samples/scores.txt
Breakpoint 1 at 0x5555555552e9
Breakpoint 1, 0x00005555555552e9 in ?? ()
Temporary breakpoint 2 at 0x5555555552f3
Temporary breakpoint 2, 0x00005555555552f3 in ?? ()
at the ret: eax = -19
0x00005555555552f0 in ?? ()
=> 0x5555555552f0:	sub    eax,DWORD PTR [rdi+0x18]
one instruction earlier: eax = 78
Reached end of recorded history; stopping.
Backward execution from here not possible.
0x00005555555552e9 in ?? ()
=> 0x5555555552e9:	endbr64
Process record is stopped and all execution logs are deleted.
```

At the `ret` `eax` is `-19`; one instruction earlier it was `78` (the load had happened, the subtraction had not); and `reverse-continue` ran back to the start of the recorded region and said so. A limit worth knowing: recording the **whole** run of this program does not work on the machine this book was written on. `record full` stopped with "Process record does not support instruction 0x62", an encoding (EVEX, AVX-512) used by the C library's `strcmp` on this processor. That is a property of one machine and one GDB, and it is why the chapter records a small region of the program's own code: it contains no such instruction. (If it did not fail on yours, nothing is wrong.)

## 9.13 Anti-debugging, briefly

Some programs try to notice a debugger and behave differently. The simplest check is **self-tracing**: a process can be traced by only one tracer, and `ptrace(PTRACE_TRACEME)` asks to be traced by its parent: it **fails** if a debugger is already attached. The lab is `guard`, which prints a code only if the call succeeds. Static analysis flags it before we run anything:

<!-- run: python3 -I ../08-static-analysis/imports.py out/guard-stripped processes -->
```console
$ python3 -I ../08-static-analysis/imports.py out/guard-stripped processes
out/guard-stripped: 2 imported functions
  processes    ptrace
```

`ptrace` is in the *processes* group of the import list: a program that imports `ptrace` is either a debugger or checking for one. Run it plainly, then under GDB:

<!-- run: out/guard-stripped -->
```console
$ out/guard-stripped
access code: 4711
```

<!-- run: ./gdbb.sh gdb/s9-detect.gdb out/guard-stripped -->
```console
$ ./gdbb.sh gdb/s9-detect.gdb out/guard-stripped
debugger detected
```

The program printed `access code: 4711` on its own and `debugger detected` under GDB: **the observation changed the behaviour**, which is the central difficulty of dynamic analysis. The answer is to catch the call and change what the program sees. `catch syscall ptrace` stops at the entry and the return; at the return `rax` holds `-1`, and we put `0` there:

<!-- listing: gdb/s9-bypass.gdb -->
```gdb
# s9-bypass.gdb - defeat the ptrace check. catch syscall stops at the entry and again at the return; at the return rax holds the
# result (-1: "already traced"), and we replace it with 0 ("not traced") before the program looks at it.
catch syscall ptrace
run
printf "stopped at the entry of ptrace(request=%ld)\n", $rdi
continue
printf "stopped at the return of ptrace: rax = %ld\n", $rax
set $rax = 0
continue
```

<!-- run: ./gdbb.sh gdb/s9-bypass.gdb out/guard-stripped | grep -v -E '^Catchpoint|^warning|^[0-9]' -->
```console
$ ./gdbb.sh gdb/s9-bypass.gdb out/guard-stripped | grep -v -E '^Catchpoint|^warning|^[0-9]'
stopped at the entry of ptrace(request=0)
stopped at the return of ptrace: rax = -1
access code: 4711
```

The program continued as if it were not being traced and printed its code. (The `grep` removes GDB's own stop reports, which name lines of the C library's source; the program's output and our `printf`s are the evidence.) Two honest notes. The sample is *ours* and the check is the simplest there is: real programs do it in less obvious ways (reading `TracerPid` from `/proc/self/status`, timing, looking for breakpoint bytes), and the independent challenge is one such. And this is a book about **understanding** programs: the aim here is to keep a lab program from lying to you, not to take apart protections on software that is not yours ([Chapter 1](../01-what-is-reverse-engineering/README.md) on the legal side).

## 9.14 Guided exercises

Every exercise has a written solution in [`exercises/solutions/ch09/`](../../exercises/solutions/ch09/) and a checker, `check_ch09.py`. Try them first.

1. **The first comparison.** At the comparison function of `tally-stripped`, which two records are compared *first*, and what does the function return? (Use `samples/scores.txt` from Chapter 8 and §9.3's script.)
2. **Who is `0x4011a5`?** In `balance`, the third change of §9.5 happened just before `0x4011a5`. Which function contains that address, and what does the instruction that changed the balance do?
3. **Decode a connection.** Give the family, port and address of the connection curl makes to `http://127.0.0.1:18087/hello.txt`, from the bytes of the `sockaddr`, **without** using the transcript's decoded printf: print the 8 bytes with `x/8xb $rsi` and decode them by hand.
4. **The chunks.** How many times is the write callback called for `big.bin`, and what are the sizes? Why are they what they are?
5. **Writes.** How many `write` system calls does `tally-stripped -q samples/scores.txt` make when its output goes to a **pipe**? Find out with GDB's `catch syscall write`, and with `strace`, and say why the number is what it is.
6. **The short option.** Is the version printer also used for `curl -V`? Use §9.9's script and its hit counts.

## 9.15 Independent challenge

`out/guard2-stripped` does two checks: `ptrace` as in §9.13, and a **second** one that the `ptrace` bypass does not touch. It prints `debugger detected (proc)` or `debugger detected (ptrace)` when it finds a debugger. Without changing the file, make it print its code under GDB, and write down which two checks it makes and how you found the second (static analysis first: its imports and strings will tell you).

## 9.16 Documentation exercise

In the GDB manual (`info gdb`, or `help catch syscall` inside GDB), find how `catch syscall` can name a **group** of system calls instead of one. Use it to find the **first** network-related system call curl makes (`catch syscall group:network`), and print its number from `$orig_rax`. Which system call is it, and is it *curl's* call or the C library's?

## 9.17 Summary

- Dynamic analysis tests a hypothesis by running the program: a breakpoint is hit or not, with these arguments or not. **Write the prediction before the run.**
- A position-independent program is loaded at an address you read from the process (`$base`); process address = file address + base. Ghidra's addresses are file addresses + `0x100000`.
- `starti`, `break *ADDRESS`, `stepi`, `x`, `printf` and `watch` are enough for a stripped program. `catch syscall` shows every call the kernel is asked for, including the ones the program's author never wrote.
- Script every session (`gdb -batch -x`, `commands`, Python): a transcript is evidence, and a change of one line is a new experiment.
- A core file is a post-mortem; `record` gives reverse stepping in a small region.
- A program can notice a debugger. Static analysis predicts it (the imports); the answer is to change what the program sees at the check.

## 9.18 What to carry forward

- The tools: `gdbb.sh`, `base.gdb`, `find_setopt.py`, `whichfunc.py`, `labserver.sh`; the scripts in `gdb/`.
- The facts: the write callback `0x13350` gets 16 KiB at a time; `getparameter` `0x19410` sees every option and the URL as `--url`; `connect` is called three times (two to `nscd`); the `XFERINFOFUNCTION` callback is `tool_readbusy_cb`, not the progress meter. Chapter 10 follows data *through* these functions; Chapter 14 returns to system calls.
