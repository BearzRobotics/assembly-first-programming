# Chapter 33 — Project 1: Investigate a Stripped Linux Utility

<!-- diagrams: 3 -->

**Prerequisites:** all of Part I to Part III of this book, above all [Chapter 3](../03-identifying-an-executable/README.md) (identifying an executable), [Chapter 8](../08-static-analysis/README.md) (static analysis), [Chapter 9](../09-dynamic-analysis-with-gdb/README.md) (dynamic analysis), [Chapter 11](../11-recovering-functions-and-interfaces/README.md) (recovering functions) and [Chapter 14](../14-system-and-library-interfaces/README.md) (system and library interfaces). Ghidra is set up as in [Appendix B](../../appendices/B-ghidra-installation-and-workflow.md).

**By the end of this project you will have:**
- Investigated an unknown, stripped Linux program from the binary alone, and recorded each step as evidence.
- Written a technical report in which every statement points to an entry of your evidence log.
- Compared your report with a complete reference investigation of the same sample and scored your own work against a rubric.
- Found a second sample's hidden differences from the first, by behaviour and by code.

This chapter is different from the others. It teaches nothing new: it asks you to **use** what Chapters 1 to 27 taught, on a program you have not seen, with nobody telling you which tool to use next. The text gives the brief, the milestones, the templates and the marking scheme. The answers are in [`reference-report.md`](../../exercises/solutions/ch33/reference-report.md); read nothing there until your own report is written.

## 33.1 The brief

A colleague hands you `out/histo`, a command-line utility. "It draws histograms from numbers. Nobody knows who built it, the source is lost, and it is run from a nightly job that fails with exit status 2 about once a week. Find out what it does, what it depends on, what it reads besides its input, and why it can exit with status 2. Do not change it."

You may run it, trace it, debug it and read its disassembly and decompilation. You may **not** read `samples/histo.c`: it is the answer key, in the repository only so that the tests can check the reference report against it. The binary is built with GCC 15.2.0 (`-O2`, stripped), PIE as Ubuntu builds by default, and linked against the C library and the math library.

```text
  your question                 your tools                    your product
  +-----------------+     +------------------------+     +--------------------+
  | what is it?     | --> | file readelf nm strings| --> |                    |
  | what does it    |     | ldd ltrace strace gdb  |     |  EVIDENCE LOG      |
  |  need?          |     | Ghidra (functions,     |     |  (one row per      |
  | what does it do?|     |  strings, decompiler)  |     |   observation)     |
  | why exit 2?     |     +------------------------+     +---------+----------+
  +-----------------+                                              |
                                                                   v
                                                         +--------------------+
                                                         |  REPORT            |
                                                         |  (every claim cites|
                                                         |   evidence IDs)    |
                                                         +--------------------+
```

## 33.2 Set up

```text
make                  # builds out/histo (the sample), out/histo2 (the challenge) and the input files in out/data
```

`make` also builds `out/histo_key` and `out/histo2_key`, the same programs with their symbols. They are the answer key for the tests. Do not open them either. The input files are made by `mkdata.py` (a fixed linear congruential sequence: they are the same on every machine). The program's own help text is all the documentation you have:

<!-- run: ./out/histo --help -->
```text
usage: histo [-w WIDTH] [-m BARLEN] [-s] [-q] [--csv] [-c FILE] [FILE...]
  -w WIDTH   bucket width (default 10)
  -m BARLEN  longest bar (default 40)
  -s         print count, min, max, mean and standard deviation
  -q         do not warn about bad lines
  --csv      print lo,hi,count instead of bars
  -c FILE    configuration file
```

Work in a copy of the chapter directory or in a directory of your own, with a directory `evidence/` for raw tool output and a copy of [`templates/evidence-log.md`](templates/evidence-log.md). The log template:

<!-- listing: templates/evidence-log.md:1-12 -->
```text
# Evidence log: <sample name>

Sample: out/histo   sha256: <paste>   Tools: <names, versions>   Started: <date>

| ID  | Question           | What I ran       | Output in        | It shows    | Status   |
|-----|--------------------|------------------|------------------|-------------|----------|
| E01 | What kind of file? | `file out/histo` | evidence/e01.txt | ELF, PIE    | observed |
| E02 | Which libraries?   | `readelf -d`     | evidence/e02.txt | (a finding) | observed |
| E03 | Reads its env?     | strace, imports  | evidence/e03.txt | (a finding) | inferred |

Status: observed (a tool printed it), inferred (a conclusion; name the evidence), guess (untested).
Every claim in the report cites at least one ID. A guess is never reported as a fact.
```

## 33.3 The six milestones

Do them in order, but expect to go back. At the end of each one, write the log rows first, the conclusion second.

**M1. Identify it.** File type, architecture, bit width, linkage, whether it is stripped, whether it is PIE, the compiler (the `.comment` section tells you), the interpreter. Record the sha256 of the sample before you do anything else. *Checkpoint:* you can say, from tool output, whether Ghidra's function list will contain names.

**M2. Dependencies.** The libraries it needs, and the functions it imports from them, grouped by purpose (files, memory, text, math, process, environment). The imports are the program's vocabulary: from them alone you should be able to write down five hypotheses about what it does. Write them down *now*, in the log, with the status `guess`; M5 will confirm or kill each one. *Checkpoint:* the number of undefined (`U`) symbols in `nm -D` is a single number you can quote:

<!-- run: nm -D out/histo | grep -c " U " -->
```text
29
```

**M3. Import into Ghidra.** Import the binary, analyse it, list the functions and strings ([`ghidra.sh`](../../tools/ghidra.sh) does that headless; Chapter 6 does it in the GUI). Which functions did Ghidra find? Is anything missing that must exist (a `main`, a function reached only through a pointer)? Chapter 4's `findmain.py` and Chapter 11's table of callbacks are the tools for the missing ones. *Checkpoint:* you know the address of `main`, and you know how you found it.

**M4. Recover the important functions.** Name and describe every function the program itself defines, in your own words and from the decompiler and disassembly, not from the answer key. For each: address, size, arguments as far as you can tell, what it calls, what calls it, which strings it uses. Give each a name and rename it in Ghidra. Draw the call graph (ASCII is fine) and the one data structure the program passes around.

**M5. Observe it running.** Test every hypothesis from M2 and every behaviour you inferred in M4 with a real run: `strace` for what it asks the kernel, `ltrace` or a `gdb` breakpoint for what it asks the C library, and your own input files for what it does with data. Boundary values are the interesting ones: empty input, a missing file, a number on a bucket boundary, a line that is not a number, a very long line, input from a pipe. Look at **the exit status of every run** (`echo $?`). Record the commands and the outputs.

**M6. Document the architecture.** Write the report from [`templates/report.md`](templates/report.md). Its centre is section 6 (the functions table and a diagram of how they call each other) and section 7 (the behaviour, each statement with the command that shows it).

```text
  M1 identify --> M2 imports --> M3 Ghidra --> M4 functions --> M5 run it --> M6 report
        ^                                           |               |
        |            a surprise sends you back      |               |
        +-------------------------------------------+---------------+
```

## 33.4 The report, and how it is marked

The report template:

<!-- listing: templates/report.md:1-17 -->
```text
# Investigation report: <sample name>

Author, date, tool versions, sha256 of the sample.

## 1. Summary
Five sentences: what the program is, what it needs, what it does, what surprised you, what you could not establish.

## 2. Scope and method
What you were asked, what you did, what you did NOT do (for example: never ran it as root, no source).

## 3. Identification   (evidence IDs)
## 4. Dependencies     (libraries, imported functions grouped by purpose, files, environment)
## 5. Architecture     (a diagram, then a table: address, size, name you gave it, one-line job, evidence)
## 6. Behaviour        (options, input format, output format, configuration, exit codes: each with a command that shows it)
## 7. Undocumented behaviour and quirks (what the help text does not say)
## 8. Limits and open questions (what is inferred, what is unknown, what you would test next)
## 9. Evidence index   (the log, ID by ID)
```

The rules for the evidence log: one row per observation; the raw output kept in a file; every claim in the report cites an ID; a guess is never reported as a fact; a claim that a run could not confirm goes under "limits". Chapter 2's `record-sample.sh` and case-folder layout are the right place to keep it.

Mark yourself against this table, honestly, before reading the reference:

| Area | Points | Full marks when |
|---|---:|---|
| Identification (M1) | 10 | type, bit width, linkage, PIE, stripped, compiler, each with its evidence ID |
| Dependencies (M2) | 15 | libraries, imports grouped by purpose, and the environment and files it touches |
| Ghidra work (M3) | 10 | function list read critically: what Ghidra missed, how you found it |
| Functions (M4) | 25 | every program-defined function located, named, described, with callers and callees |
| Observation (M5) | 20 | every behaviour backed by a run, boundary cases tried, exit status of each run recorded |
| Report quality (M6) | 15 | a reader could repeat each step from your report alone; a diagram; open questions stated |
| Honesty | 5 | no guess presented as a fact; every limit named |

Below 60: go back to M5. A report with many claims and few boundary runs is the usual cause.

## 33.5 Guided exercises

Each is a small, closed question about `out/histo`. They are warm-ups for M5 and can be done in any order, before or during the milestones.

1. **The exit statuses.** `histo` can exit with 0, 1, 2, 3 and (in one rare case you can only prove from the code) 4. Find which input or situation produces each, with a command for each that you ran. Which of them can a nightly job cause by feeding it a file with a few bad lines? What is the threshold, and where does it come from?
2. **Where does the configuration come from?** The program reads a configuration file. Find *every* place it looks, in what order, and what the file's format is: which keys it accepts, what it does with a key it does not know, and what `width = 25` (with spaces around the equals sign) does. Use `strace` for the order and a debugger or Ghidra for the keys. A file name you find in `strace` output is evidence; a key name you find in `strings` is a hypothesis until you have run it.
3. **What the help does not say.** Find every option and every environment variable that `--help` does not mention. For each: where in the program you found it, and a run that shows its effect.

## 33.6 Independent challenge: the other build

`out/histo2` is the same program after "a small change". Find **every** difference between the two programs' behaviour (there are two) and show each with a pair of commands and the two outputs. Then find each difference in the code: the address in `histo2` where it lives and what changed there. You may use Ghidra's version tracking, `cmp -l`, a diff of the two disassemblies, or differential runs; say which you used and why. Chapter 23's comparison methods are the starting point.

## 33.7 Documentation exercise

The program reads its options with `getopt_long` (you saw it among the imports). Find in the official manual, the Linux man-pages `getopt(3)` page, what it says about **abbreviated long options** and about the argument `--`. Then verify both by experiment on `out/histo`: which abbreviation of `--csv` still works, what happens with `--c`, and how to make `histo` read a file whose name is `-s`. One of the abbreviations you try applies to an option that `--help` does not list: say so.

## 33.8 Check your work, then compare

When your report is finished, run its numbers against the program, compare with the reference and score yourself. The reference investigation's facts are all checked mechanically against the sample (`make test`); the reference report makes 26 claims, and the checker confirms that count:

<!-- expect: python3 -I ../../exercises/solutions/ch33/check_ch33.py --list-claims => 26 claims -->

Things the reference found that most first reports miss (do not read on if you want to find them yourself): the program does not read exactly what its help text says it reads; one of its two documented-looking failure modes is reachable by input alone and silently changes the output as well as the exit status; and Ghidra's function list is incomplete in two places.

## 33.9 Summary and what to carry forward

- A reverse-engineering report is a set of **claims tied to evidence**. The evidence log is the product; the report is its summary.
- The order of the milestones is a discipline, not a law: each surprise sends you back, and the log records that.
- Imports give hypotheses; runs give facts; code gives the reason. A finding needs at least two of the three.
- Boundary inputs and the exit status of every run found more in this sample than any amount of reading.

Chapter 34 does the same for data instead of code: an unknown file format and no program that writes it.
