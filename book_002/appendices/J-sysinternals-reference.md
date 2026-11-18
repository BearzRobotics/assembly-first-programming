# Appendix J — Sysinternals Reference

The Sysinternals tools that a Windows investigation reaches for. **Read this first: five of the tools in this appendix were run for this book, on Windows 11 (10.0.22631), and the others were not.** Run: **Process Monitor**, **Handle**, **ListDLLs**, **Strings**, **Sigcheck** and the command-line version of **Autoruns** (`autorunsc`); their short, pinned transcripts are in Chapters 18, 20 and 21, and J.4 lists each. Not run, and *written from documentation, not run*: **Process Explorer** (a graphical tool that was not driven), **TCPView**, **ProcDump**, **Streams**, **PendMoves**/**MoveFile**, **RegJump** and **PsExec**. The suite came from the official `SysinternalsSuite.zip` at `download.sysinternals.com`: `winget`'s download of it failed its hash check and the book did not override that, so the zip was fetched directly and its Authenticode signatures verified (the zip's SHA-256 was `E7F49D1F4477E416B3051636DC44929B20AE025B46A1EE4CD8C1F1E869AF6AE6` on 2026-11-17; Sysinternals updates in place, so a later download hashes differently). What is not run is written from the author's knowledge of the tools and of their documentation at *learn.microsoft.com/sysinternals* (not cached in `reference/manuals/`, not fetched while writing). **Options and column names may differ in your version: run the tool with `/?` or `-?` and read its page before relying on a flag recalled here.** For each tool, the table says what question it answers and where the *tested* alternative in this book is.

The chapters that use a Sysinternals tool, or say where one would have been the next step, are: [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md) (the analysis machine), [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md) (observing a program's calls), [Chapter 21](../chapters/21-investigating-windows-applications/README.md) (an unknown application).

## J.1 The tools, by question

| Question | Tool | What it shows | A tested alternative in this book |
|---|---|---|---|
| What files, registry keys and processes does the program touch, in order? | **Process Monitor** (`Procmon.exe`) | a live trace of file, registry, process and network operations with the stack of each; filters on process name, path, result. *Run:* [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md) (files, registry, process creation of `apisurvey.exe`) and [Chapter 21](../chapters/21-investigating-windows-applications/README.md) (a missing DLL searched for) | `cdb` breakpoints on `ntdll!NtCreateFile` etc., and API tracing under Wine, Chapter 20 |
| What is running, with what parent, which DLLs and handles? | **Process Explorer** (`procexp.exe`) | a process tree, per-process DLLs and handles, command line, signature check, strings in memory | `cdb`'s `lm`, `!peb` ([Appendix I](I-windbg-reference.md)) |
| Which DLLs has a process loaded? | **ListDLLs** (`Listdlls.exe`) | the modules of a process. *Run:* [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md), on a running `clicker.exe` | `lm`/`lmvm` in `cdb` |
| Which handles (files, keys) does it hold? | **Handle** (`handle.exe`) | open handles, searchable by name; `-a` lists every type, `-p` selects a process. *Run:* [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md), `handle64 -a -p clicker.exe` | none needed |
| Is this file signed, and what is its hash and version? | **Sigcheck** (`sigcheck.exe`) | Authenticode status, publisher, hashes, version strings, a VirusTotal lookup option. *Run:* [Chapter 21](../chapters/21-investigating-windows-applications/README.md) (our programs unsigned, `kernel32.dll` and `Procmon64.exe` signed) and [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md) (the suite's tools) | PowerShell `Get-AuthenticodeSignature`, run in [Chapter 15](../chapters/15-pe-coff-internals/README.md) |
| What is in this binary? | **Strings** (`strings.exe`) | printable ASCII **and** UTF-16 strings by default. *Run:* [Chapter 21](../chapters/21-investigating-windows-applications/README.md) (`strings64 -n 5 clicker.exe` prints the UTF-16 `Click me`) | GNU `strings` ([Chapter 3](../chapters/03-identifying-an-executable/README.md)); Windows programs keep many strings as UTF-16, so GNU `strings` needs `-el` |
| What starts automatically? | **Autoruns** (`autoruns.exe`, `autorunsc.exe`) | every autostart location: run keys, services, scheduled tasks, drivers. *Run:* `autorunsc64 -a * -c` (CSV), [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md); the list itself belongs to the machine and is not kept | none needed |
| Which network connections and listeners exist? | **TCPView** (`tcpview.exe`) | endpoints per process | `strace`/the proxy of [Chapter 13](../chapters/13-system-and-library-interfaces/README.md) and [Chapter 24](../chapters/24-reverse-engineering-network-protocols/README.md) (Linux) |
| What does a crash dump contain? | **ProcDump** (`procdump.exe`) | writes a memory dump when a condition occurs (crash, CPU spike, a trigger) | `.dump /ma` in WinDbg (documentation, not run) |
| Which NTFS streams does a file have? | **Streams** (`streams.exe`) | alternate data streams | none |
| Which pending file operations will run at reboot? | **PendMoves**, **MoveFile** | the rename/delete queue | none: this is the "pending update" suspicion of [Chapter 15](../chapters/15-pe-coff-internals/README.md), left unexplained there |
| What does the program do to the registry? | **Process Monitor** with a registry filter; **RegJump** to open a key | | `reg query` output in [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md) |
| Run something as another account or elevated | **PsExec** | runs a command locally or remotely | not needed here |

## J.2 A working method with Process Monitor (the command-line capture was run; the GUI filter steps are from documentation)

*Run on Windows 11, without the window:* `procmon /AcceptEula /Quiet /Minimized /BackingFile pm.pml` starts a capture into a file; the programs run; `procmon /Terminate` ends it (the log is closed only then: end the ssh session or kill the process first and the file is unusable); `procmon /OpenLog pm.pml /SaveAs pm.csv` writes CSV with the columns *Time of Day, Process Name, PID, Operation, Path, Result, Detail*, which a script can filter by process name (a filter file loaded with `/LoadConfig` is an option I read in the documentation and did not run; I filtered the CSV in Python instead: [`vm_sysinternals.py`](../chapters/21-investigating-windows-applications/vm_sysinternals.py)). An unfiltered capture of a few seconds of an idle machine was 28 MB and about 73,000 events; a longer one was 128 MB.

By hand, in the window (*written from documentation, not run*):

1. Start the tool *before* the program, with capture on; clear it (the trace fills with unrelated noise within seconds).
2. Set the filter first: `Process Name` *is* `yourprogram.exe`, then add `Operation` filters as you learn what you want (for example only `RegOpenKey`, `CreateFile`, `WriteFile`).
3. Run the program once, stop the capture, save it (`.PML`); an investigation report should cite the saved capture, as [Appendix Q](Q-reverse-engineering-report-template.md) asks for evidence files.
4. The `Result` column matters as much as the operation: `NAME NOT FOUND` on a registry key or a DLL name is how you find the *search order* a program uses and where a planted file would be loaded ([Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md) demonstrates the search order with a decoy DLL on a real Windows machine, and [Chapter 21](../chapters/21-investigating-windows-applications/README.md) shows the `NAME NOT FOUND` lines for a missing `helper.dll`, run).
5. The stack tab of an event shows which module made the call: use it to link an operation back to a function in Ghidra.

## J.3 What was run, with its transcript

| Tool and command | Program | Where | Transcript |
|---|---|---|---|
| `procmon` capture, `/OpenLog /SaveAs` | `apisurvey.exe` | Chapter 20, sections 20.5 and 20.6 | `chapters/20-.../transcripts/sysint-procmon-apisurvey.txt` |
| `procmon` capture, `/OpenLog /SaveAs` | `greeter.exe`, `host.exe` | Chapter 21, section 21.9 | `chapters/21-.../windows/sysint/procmon-*.txt` |
| `handle64 -a -p` | `clicker.exe` | Chapter 20, section 20.4 | `.../transcripts/sysint-handle-clicker.txt` |
| `listdlls64` | `clicker.exe` | Chapter 20, section 20.3 | `.../transcripts/sysint-listdlls-clicker.txt` |
| `strings64 -n` | `host.exe`, `clicker.exe` | Chapter 21 | `.../windows/sysint/strings.txt` |
| `sigcheck64` | `greeter.exe`, `kernel32.dll`, `Procmon64.exe` | Chapter 21; Chapter 18 for the suite | `.../windows/sysint/sigcheck.txt`, `.../transcripts/sysint-suite.txt` |
| `autorunsc64 -a * -c` | the machine | Chapter 18, section 18.4 | `.../transcripts/sysint-suite.txt` (columns and categories only) |

`make test` in those chapters checks the stored transcripts against what Linux can say about the same programs; `vm_sysinternals.py` re-records them on a Windows machine that has the suite in `C:\Tools\Sysinternals`. Two facts from the runs worth knowing: the Sysinternals tools write UTF-16 when their output is not a console (an `ssh` session), so a script must decode it; and a process that Windows ends with its session (a `start /b` capture whose `ssh` session ended) leaves a Process Monitor log that was never closed.

## J.4 Safety

Sysinternals tools are signed by Microsoft and run with the privileges of whoever starts them. Process Monitor loads a kernel driver, and PsExec can run code on other machines: use them on the analysis machine of [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md), never on a machine that matters. Download them from Microsoft's site, check the signature of what you downloaded (`sigcheck` can check itself), and keep the analysis machine's network isolated while samples run.
