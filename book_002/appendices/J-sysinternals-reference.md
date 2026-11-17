# Appendix J — Sysinternals Reference

The Sysinternals tools that a Windows investigation reaches for. **Read this first: none of the tools in this appendix was run for this book.** The Windows 11 machine that Chapters 15 and 18 to 22 used could not install the Sysinternals Suite (the package manager refused the download because its hash did not match, and the book did not override that), so no output from any of these programs appears anywhere in it. What follows is written from the author's knowledge of the tools and of their documentation at *learn.microsoft.com/sysinternals* (not cached in `reference/manuals/`, not fetched while writing). **Options and column names may differ in your version: run the tool with `/?` or `-?` and read its page before relying on a flag recalled here.** For each tool, the table says what question it answers and where the *tested* alternative in this book is.

The chapters that tell you where a Sysinternals tool would have been the next step say so: [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md) (the analysis machine), [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md) (observing a program's calls), [Chapter 21](../chapters/21-investigating-windows-applications/README.md) (an unknown application).

## J.1 The tools, by question

| Question | Tool | What it shows | A tested alternative in this book |
|---|---|---|---|
| What files, registry keys and processes does the program touch, in order? | **Process Monitor** (`Procmon.exe`) | a live trace of file, registry, process and network operations with the stack of each; filters on process name, path, result | [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md): `cdb` breakpoints on `ntdll!NtCreateFile` etc., and API tracing under Wine |
| What is running, with what parent, which DLLs and handles? | **Process Explorer** (`procexp.exe`) | a process tree, per-process DLLs and handles, command line, signature check, strings in memory | `cdb`'s `lm`, `!peb` ([Appendix I](I-windbg-reference.md)) |
| Which DLLs has a process loaded? | **ListDLLs** (`Listdlls.exe`) | the modules of a process | `lm`/`lmvm` in `cdb` |
| Which handles (files, keys) does it hold? | **Handle** (`handle.exe`) | open handles, searchable by name | none run |
| Is this file signed, and what is its hash and version? | **Sigcheck** (`sigcheck.exe`) | Authenticode status, publisher, hashes, version strings, a VirusTotal lookup option | PowerShell `Get-AuthenticodeSignature`, run in [Chapter 15](../chapters/15-pe-coff-internals/README.md) |
| What is in this binary? | **Strings** (`strings.exe`) | printable ASCII and Unicode strings | GNU `strings` ([Chapter 3](../chapters/03-identifying-an-executable/README.md)); Windows programs keep many strings as UTF-16, so use `strings -el` |
| What starts automatically? | **Autoruns** (`autoruns.exe`, `autorunsc.exe`) | every autostart location: run keys, services, scheduled tasks, drivers | none run |
| Which network connections and listeners exist? | **TCPView** (`tcpview.exe`) | endpoints per process | `strace`/the proxy of [Chapter 13](../chapters/13-system-and-library-interfaces/README.md) and [Chapter 24](../chapters/24-reverse-engineering-network-protocols/README.md) (Linux) |
| What does a crash dump contain? | **ProcDump** (`procdump.exe`) | writes a memory dump when a condition occurs (crash, CPU spike, a trigger) | `.dump /ma` in WinDbg (documentation, not run) |
| Which NTFS streams does a file have? | **Streams** (`streams.exe`) | alternate data streams | none |
| Which pending file operations will run at reboot? | **PendMoves**, **MoveFile** | the rename/delete queue | none: this is the "pending update" suspicion of [Chapter 15](../chapters/15-pe-coff-internals/README.md), left unexplained there |
| What does the program do to the registry? | **Process Monitor** with a registry filter; **RegJump** to open a key | | `reg query` output in [Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md) |
| Run something as another account or elevated | **PsExec** | runs a command locally or remotely | not needed here |

## J.2 A working method with Process Monitor (documentation, not run)

1. Start the tool *before* the program, with capture on; clear it (the trace fills with unrelated noise within seconds).
2. Set the filter first: `Process Name` *is* `yourprogram.exe`, then add `Operation` filters as you learn what you want (for example only `RegOpenKey`, `CreateFile`, `WriteFile`).
3. Run the program once, stop the capture, save it (`.PML`); an investigation report should cite the saved capture, as [Appendix Q](Q-reverse-engineering-report-template.md) asks for evidence files.
4. The `Result` column matters as much as the operation: `NAME NOT FOUND` on a registry key or a DLL name is how you find the *search order* a program uses and where a planted file would be loaded ([Chapter 20](../chapters/20-windows-apis-and-runtime-behavior/README.md) demonstrates the search order with a decoy DLL on a real Windows machine).
5. The stack tab of an event shows which module made the call: use it to link an operation back to a function in Ghidra.

## J.3 Safety

Sysinternals tools are signed by Microsoft and run with the privileges of whoever starts them. Process Monitor loads a kernel driver, and PsExec can run code on other machines: use them on the analysis machine of [Chapter 18](../chapters/18-building-a-windows-analysis-environment/README.md), never on a machine that matters. Download them from Microsoft's site, check the signature of what you downloaded (`sigcheck` can check itself), and keep the analysis machine's network isolated while samples run.
