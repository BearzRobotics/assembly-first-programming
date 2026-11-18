# Chapter 34 — Project 3: Investigate a Native Windows Application

<!-- diagrams: 2 -->

Chapters 15 and 18 to 22 taught the pieces: the PE format, a Windows analysis environment, native debugging, the Windows API, and what a Windows application leaves behind.
This chapter is the first of the three capstones that need nothing new. You get one program, `stockroom.exe`, and you write the report about it. The report is the product.
Nobody tells you what the program does; the chapter tells you how to know, how to record it, and how your report will be judged.

You need: [Chapter 15](../15-pe-coff-internals/README.md) (PE files), [Chapter 18](../18-building-a-windows-analysis-environment/README.md) (the environment),
[Chapter 20](../20-windows-apis-and-runtime-behavior/README.md) (API tracing) and [Chapter 21](../21-investigating-windows-applications/README.md) (the investigation habits), and from Book 1
[Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugging) and [Chapter 23](../../../book_001/chapters/23-documentation/README.md) (documentation). The Linux and WSL setup is
[Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md); Ghidra is [Appendix B](../../appendices/B-ghidra-installation-and-workflow.md).

By the end of this chapter you can:
- run a short, bounded investigation of a PE program from identification to a written report, with an evidence log that backs every finding;
- separate what you observed, what you inferred and what you did not test, and say so in the report;
- find behaviour that the program's own usage text does not mention, and verify it by experiment;
- prove an interface (here a structure passed to a plug-in) with a test program of your own instead of a guess.

## 34.1 The brief

> *Client request.* Our shop uses `stockroom.exe`, a small console tool written by someone who has left. We have no source. Before we move it to a new machine we need a technical report:
> what it needs, what it reads and writes, what commands it has, what its exit codes mean, how its plug-ins work, and anything it does that its help text does not say.
> The report must let someone else reimplement its observable behaviour without ever seeing the program.

The deliverable is one Markdown file following the template of section 34.7, plus an evidence log. You work from the binary only. The source is `samples/stockroom.c`:
it is the answer key, and you read it **after** your report is finished, to mark yourself (section 34.8), not before.

Where this runs. `stockroom.exe` is a Windows program, cross-built on Linux by MinGW-w64 and run **under Wine 10.0**, headless (no window on your desktop: every Wine command goes through `xvfb-run`).
**Nothing in this chapter ran on Windows.** Wine is a compatibility layer: where the report says "ran", it means "ran under Wine", and the chapter says in section 34.9 what a real Windows machine would add.

```text
   the evidence flow of the project
   ---------------------------------------------------------------------
     stockroom.exe  --static-->  facts  --+
     (the binary)   --dynamic->  facts  --+-->  evidence log --> report --> rubric
     your own test programs  --> facts  --+     (one row per       (claims,   (20 points)
                                                 command)           numbered)
   a claim without a log row is an opinion; a log row without a claim is just a note
```

## 34.2 Set up

Build everything, and look at what you were given.

```sh
cd book_002/chapters/34-project-windows-application
make                 # builds out/stockroom.exe (stripped), two plug-ins, and a lab directory out/lab with data
make warm            # one Wine start-up in the private prefix (about half a minute the first time)
```

<!-- run: ls out/lab -->
```text
items.csv
report_csv.dll
report_text.dll
stockroom-audit.ini
stockroom.exe
stockroom.ini
```

`out/lab` is your scratch directory: copy it (`cp -r out/lab out/mylab`) whenever you want to change its files. The tools are the ones you already know, plus three small helpers that this chapter copies from Chapters 20 and 21 so that it stands alone:
`pe.py` (a PE reader), `apitrace.py` (what API calls a program makes, from Wine's `+relay` trace) and `winerun.sh` (runs a Windows program under Wine in a private prefix, headless).
Ghidra is `../../tools/ghidra.sh`.

## 34.3 The rules of evidence

1. **One row per command** in the evidence log (template: `templates/evidence-log-template.md`). Copy the command exactly; copy the one line of result that matters.
2. **Three kinds of statement**, and the report marks which is which: *observed* (a log row shows it), *inferred* (you reasoned from observations: say "looks like"), *not tested* (say so in section 13).
3. **Every behaviour claim is tested by changing something.** To say "the program reads X", change X and run again. A name found in the strings list is a hypothesis, not a finding.
4. **Numbers are measured.** Addresses and sizes come from a tool and are written with the tool's name; the tool's version goes in the report header.
5. **Do not open `samples/stockroom.c`** until the report is finished.

## 34.4 Milestone zero: the start every investigation shares

The first questions have the same answers for every Windows program. Here they are for this one, with the output of the tools you will use all chapter.

<!-- run: file out/stockroom.exe -->
```text
out/stockroom.exe: PE32+ executable for MS Windows 5.02 (console), x86-64 (stripped to external PDB), 9 sections
```

<!-- run: python3 pe.py headers out/stockroom.exe | head -6 -->
```text
machine     0x8664 (x86-64)
format      PE32+
subsystem   3 (console)
image base  0x140000000
entry rva   0x1420
dll         no
```

The DLLs it depends on, from the import table (the names of the functions are your job, in exercise 1):

<!-- run: python3 pe.py imports out/stockroom.exe | grep '^[A-Za-z0-9]*\.dll' -->
```text
ADVAPI32.dll (1)
KERNEL32.dll (23)
msvcrt.dll (45)
```

Run it once, to see that the lab works. These are your only two lines of output for now:

<!-- run: cd out/lab && ../../winerun.sh stockroom.exe version; echo "exit $?" -->
```text
stockroom 1.0 (book 2, chapter 34)
exit 0
```

<!-- run: cd out/lab && ../../winerun.sh stockroom.exe 2>&1; echo "exit $?" -->
```text
usage: stockroom list|low|value|report|version
exit 2
```

Notice what the usage text promises: five words. Whether that is all the program does is the sort of question a report exists to answer.

## 34.5 Guided exercises

The seven milestones are the seven exercises. Do them in order; each one adds rows to your evidence log. A solution for each is in `book_002/exercises/solutions/ch34/` (`exN-answer.md`); look only after you have written your own finding.

1. **Identify and list the dependencies (M1).** From the three outputs above and `pe.py imports`: format, architecture, subsystem, image base, whether it is stripped, which compiler built it (what in the file tells you?),
   the three DLLs and the **named imports that predict behaviour**. Write the prediction as a list of guesses: "it probably reads a ... because it imports ...". The later exercises test your guesses.
2. **Find and test every input (M2).** Which files, environment variables, registry values and command-line words does the program use? Start from your import guesses and from `../../tools/ghidra.sh out/stockroom.exe strings`.
   For each input, change it in a copy of `out/lab` and run again; record what changed. Include the data file's rules: what makes a line "bad", how many rows are kept, where the complaint goes.
   (The registry in Wine's private prefix is edited with `../../winerun.sh reg add ...`; remove what you add.)
3. **Recover the program's own functions (M3).** Import the file in Ghidra (`../../tools/ghidra.sh out/stockroom.exe functions`). Of the functions Ghidra finds, which ones are the program's and which are the C runtime's?
   Find `main` without its name (hint: the entry point is not `main`; ask which function uses the usage string). Decompile it (`decompile 0xADDRESS`) and give each function you keep a name. Report addresses and sizes.
4. **Observe the API calls (M4).** Use `python3 ../../apitrace.py --only NAME,NAME stockroom.exe COMMAND` from `out/lab` (the output format is Chapter 20's). Count the program's own calls to the functions of your import list in one run of one command.
   Does the count agree with your reading of the decompilation?
5. **Prove the plug-in interface (M5).** How does the program choose and call a plug-in? What are its arguments? One of them is a pointer to an array of records: what is a record's size and layout? Do not guess:
   write a plug-in of your own (a few lines of C, built with `x86_64-w64-mingw32-gcc -shared`) that reports what it receives, and use it.
6. **Find what the usage text does not say (M6).** Compare the usage text with the strings and the decompiled comparisons. Something is there that is not advertised. Find what enables it, what it computes, and show that your explanation is right by reproducing its output with a short script of your own on data that you choose.
7. **Exit codes and errors (M7).** Provoke every message and every exit status you can find in the code, and write the complete table: situation, message (standard output or standard error?), exit status.

## 34.6 Independent challenge

**Write the report.** Use the template of section 34.7 for `stockroom.exe` and its two plug-ins, with an evidence log, and mark yourself with the rubric of section 34.8. A reimplementer who has only your report should be able to build a program that behaves the same for every command,
data file and error you describe. The reference report is in `book_002/exercises/solutions/ch34/report.md`: compare it with yours only after you have scored yourself. Differences are not all mistakes of yours; check each one by experiment before you change your mind.

## 34.7 The report template

<!-- run: cat templates/report-template.md -->
```text
# Technical report: <program>

Analyst, date of the build you examined, tool versions (Ghidra, Wine, compiler of your own samples).

## 1. Summary            (five sentences a stranger can act on)
## 2. Scope, method, what was NOT done   (static / dynamic; every place where "ran" means "ran under Wine")
## 3. Identification     (format, architecture, subsystem, stripped or not, how it was built)
## 4. Dependencies       (libraries, the imports that predict the behaviour, what is absent)
## 5. Architecture       (the program's own functions with addresses and sizes; the call structure)
## 6. Inputs             (files, environment, registry, command line: each one tested)
## 7. Commands and outputs   (a table: invocation, output, exit status)
## 8. File formats and data rules
## 9. Interfaces         (plug-ins, exports, structures: how each was proved)
## 10. Behaviour that is not documented   (what you found, how you know, what you only infer)
## 11. Windows API use   (the calls the program itself makes, counted)
## 12. Exit codes and errors
## 13. Limits            (what you did not test, and why)

Number every finding (C1, C2, ...) and cite the evidence log row(s) for it.
```

Where the sections come from:

```text
   milestone        feeds report section
   ------------------------------------------------------
   1 identify       3 Identification, 4 Dependencies
   2 inputs         6 Inputs, 8 File formats and data rules
   3 functions      5 Architecture
   4 API calls      11 Windows API use
   5 plug-ins       9 Interfaces
   6 undocumented   10 Behaviour that is not documented
   7 exit codes     7 Commands and outputs, 12 Exit codes
   always           1 Summary (last), 2 Scope, 13 Limits
```

## 34.8 The rubric (20 points)

Score yourself honestly; the reference report is the yardstick, but your own tests decide when you differ.

| Points | What earns them |
|---|---|
| 2 | Identification: format, architecture, subsystem, stripped, builder, each backed by a log row |
| 2 | Dependencies: the DLLs and the imports that predict behaviour; what is absent (the program creates no process and uses no network: how do you know?) |
| 3 | Architecture: the program's own functions with addresses and sizes; where `main` is and how you found it; what is inlined |
| 4 | Inputs: every input source found **and changed to test it** (ini, data file with its rules, environment, registry) |
| 3 | Behaviour: the complete command table with outputs and exit statuses, the error table |
| 2 | Interface: the plug-in contract (name, arguments, structure layout) proved by your own test plug-in |
| 2 | Undocumented behaviour: found, enabled, explained, reproduced by your own script |
| 2 | Honesty: claims numbered with evidence rows; inferences marked; a Limits section that names what was not run (real Windows, a debugger) |

Fewer than 14: redo the milestones that lost points. 14 to 17: the report is useful; list what to improve. 18 and over: you could hand it to a reimplementer.

## 34.9 What this chapter did not run

- **Real Windows.** Everything ran under Wine 10.0 or statically. The behaviours that depend on Windows itself are named in the reference report's Limits: the DLL search order for the plug-in name, the registry on a real system, ini-file handling of non-ASCII text.
- **A debugger session.** Chapter 19 teaches WinDbg and its console twin `cdb`; this chapter has no pinned debugger output. If you have a Windows machine, a good extra row for your log is the plug-in name as it reaches `LoadLibraryA`.
  *From the documentation, not run:* `cdb -c "bp KERNELBASE!LoadLibraryA; g; .printf \"%ma\\n\", @rcx; q" stockroom.exe report` stops at the breakpoint and prints the string in `rcx` (the first argument in the Microsoft x64 convention).
  If the breakpoint does not bind, `x *!LoadLibraryA` shows where the function lives on your build.
- **Process Monitor and the Sysinternals tools** (not available here): they would show the same file and registry accesses and, in addition, the failed ones of the loader.
- **A documentation exercise.** Read the Microsoft documentation of `GetPrivateProfileStringA`, parameter `lpFileName`: where does the system look when the name has no path? Then show that the program's own string (find it in Ghidra) was written with that in mind, by experiment.
  The solution (`doc-answer.md`, `iniprobe.c`) is tested under Wine.

## 34.10 Summary and what to carry forward

- A report is a set of numbered claims, each tied to a command you ran. The tools find hypotheses; changing the input proves them.
- Behaviour hides in places usage text does not reach: a configuration switch, an environment variable, a name found only in the strings.
- An interface you cannot read in the source is proved by a program of your own that stands where the peer stands.
- "Ran under Wine" and "ran on Windows" are different sentences; use the right one.

Next: [Chapter 35](../35-project-undocumented-protocol/README.md) does the same for a network protocol, and [Chapter 36](../36-project-clean-room-reimplementation/README.md) turns a report into an independent implementation.
