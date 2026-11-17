# Appendix I — WinDbg Reference

The commands of WinDbg (the debugger from Microsoft's Debugging Tools for Windows), written for someone who has used GDB ([Appendix H](H-gdb-reference.md)). WinDbg and `cdb` (its console twin; same engine, same commands) were installed on a real Windows 11 machine (build 10.0.22631) for this book. **What that means for this appendix:** only the commands listed in H.1 were *run*, in the stored transcripts of [Chapters 15, 18, 19, 20 and 21](../chapters/19-native-windows-debugging/README.md); everything else below is **from the documentation, not run**: the *Debugger Commands* reference on Microsoft Learn (not cached in `reference/manuals/`: this book did not fetch those pages, so find them by name: "Debugging Tools for Windows", "Debugger Commands", "Symbol path for Windows debugging"). A command you find here that is not in H.1 may differ in detail on your build; check the Microsoft page before depending on it. The machine used was a virtual machine without kernel debugging, so every command that needs a kernel target is not covered at all.

## I.1 What actually ran

The command names found in the stored transcripts (`cdb -c '...'` lines and typed `0:000>` prompts), extracted by `samples/windbg_ran.sh` at test time. `!dh`, `!sym` and the `.`-commands are *meta* commands; `!` commands are extension commands:

<!-- run: samples/windbg_ran.sh -->
```text
samples/windbg_ran.sh: 3: cd: can't cd to samples/../../chapters
```

How each was used (all on Windows, all in a stored transcript): `bp MODULE!FUNC` and `bu` (deferred: set before the module loads) with `g`; `k` and `gu` (go up: run until the current function returns); `r` and `dq @rsp+28 L1` to read the fifth argument; `da @rdx` (an ASCII string through a pointer); `.exr -1` (the last exception record); `sxe ld:plug` (break when a module named `plug` loads) and `lm`/`lmvm` (loaded modules, verbose); `x module!*` (every symbol of a module); `ln ADDR` (the nearest symbol); `!sym noisy` with `.reload /f` (watch the debugger look for symbols); `!dh` (dump the PE headers of a module); `bc *` (clear breakpoints). The invocation `cdb -c 'COMMANDS; q' program.exe` runs a list and quits, which is how every transcript was made.

## I.2 Starting and stopping

| Task | WinDbg / cdb | GDB equivalent |
|---|---|---|
| launch | `cdb prog.exe args`; WinDbg: *File, Launch executable* | `gdb --args prog args` |
| attach / detach | `cdb -p PID`; `.detach` | `attach`, `detach` |
| go / continue | `g` | `continue` |
| step into / over | `t` / `p` | `stepi` / `nexti` (these are instruction steps) |
| run until return | `gu`; `pt` (until the next return) | `finish` |
| run to address | `g ADDR` | `until`, `tbreak` + `continue` |
| quit | `q` (ends the process); `qd` (quit and detach) | `kill`, `quit` |
| initial breakpoint | the debugger breaks at process start (`ntdll!LdrpDoDebuggerBreak`) before your code: `g` once to reach the program; `-g` skips it | `starti` |

## I.3 Breakpoints and events

| Task | Command |
|---|---|
| set | `bp ADDR` or `bp module!function`; `bu module!function` (re-resolved when the module loads: use it for DLLs not loaded yet); `bm module!pre*` (by pattern) |
| data breakpoint | `ba w4 ADDR` (write, 4 bytes), `ba r8 ADDR`, `ba e1 ADDR` (execute) |
| list / clear / off | `bl`; `bc N` or `bc *`; `bd N`; `be N` |
| conditional | `bp ADDR ".if (@rcx == 5) {} .else {gc}"` |
| break on event | `sxe ld:name` (a module loads), `sxe av` (access violation), `sxe ct` (thread creation), `sxe -c "cmds" ...`; `sx` lists them, `sxd` makes one a second-chance-only break |
| exception details | `.exr -1` (the record of the last exception), `.ecxr` (switch to the exception's context), `!analyze -v` (automatic diagnosis) |

First-chance and second-chance exceptions: WinDbg breaks at a **first chance** when the fault occurs (the program may handle it) and at a **second chance** when nothing did; the Chapter 19 transcript of the faulting sample shows the first-chance report and the `.exr -1` output. The `@` prefix (`@rsp`, `@rip`) forces a register name in an expression where a symbol of the same name could be meant.

## I.4 Looking at things

| You want | Command |
|---|---|
| stack | `k` (call stack), `kb` (with the first arguments), `kn` (with frame numbers), `kP` (with parameters, needs symbols); `~*k` (every thread) |
| registers | `r`, `r rax`, `r rax=5`, `rip` |
| memory | `db ADDR` (bytes), `dw`, `dd`, `dq ADDR` (8-byte words), `da ADDR` (ASCII), `du ADDR` (Unicode, the Windows wide strings), `dps ADDR` (words with the symbol each points to), `L N` limits the length: `dq @rsp L4` |
| a structure | `dt module!_STRUCT ADDR` (needs a symbol file with types: Microsoft's PDBs have them; a stripped program's does not) |
| code | `u ADDR` (disassemble), `uf function` (whole function), `ln ADDR` (nearest symbol) |
| modules | `lm` (list), `lm m name` (one), `lmvm name` (verbose: version, timestamp, checksum, PDB), `x module!pattern` (symbols) |
| headers of a module | `!dh module` (PE headers), `!dh -f module` |
| the process | `!peb` (process environment block: image path, loaded modules, environment), `!teb`, `|` (process), `~` (threads), `!address ADDR` (what memory is this) |

WinDbg prints numbers in hexadecimal by default and accepts the `0n` prefix for decimal (`0n42`).

## I.5 Symbols

The *symbol path* tells the debugger where to find `.pdb` files. The usual path is `srv*C:\symbols*https://msdl.microsoft.com/download/symbols`: a local cache, then Microsoft's public symbol server (the path form and the server address are from the documentation; Chapter 15's transcript shows the client fetching `kernel32.pdb` from it). Commands: `.sympath` (show or set), `.symfix` (set the Microsoft path), `.reload /f` (reload all, forcing), `.reload /f module.dll`, `!sym noisy` (print every attempt, which is how you find out why a symbol did not load), `!sym quiet`, `lmvm module` (does the PDB match: "pdb symbols" versus "export symbols"). A PDB is identified by the **GUID and age** stored in the module's CodeView debug entry, not by file name: [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md) computes the lookup key `NAME.pdb/<GUID+age>/NAME.pdb` independently and shows `cdb` refusing a PDB of a different build.

## I.6 Writing it down

`.logopen FILE` / `.logclose` (copy the session to a file), `.echo TEXT` (a marker in the log), `.dump /ma FILE.dmp` (a full-memory crash dump; open one later with `windbg -z FILE.dmp`), `.cls` (clear the screen), `.hh COMMAND` (open the help on a command: the quickest way to the exact documentation on your build). The investigation-report template for the findings is [Appendix Q](Q-reverse-engineering-report-template.md).

## I.7 Pointers into the book

- Native debugging end to end, with the transcripts: [Chapter 19](../chapters/19-native-windows-debugging/README.md).
- Symbols and PDB matching: [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md).
- Following API calls (`ntdll` stubs, system call numbers) with it: [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md).
- WinDbg's GUI (docking windows, the time-travel debugging recorder) is not covered: it was not run.
