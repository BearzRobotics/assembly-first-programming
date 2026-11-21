# Chapter 28 — Clean-Room Principles

<!-- diagrams: 5 -->

**Prerequisites:** Book 2, [Chapter 24](../24-reverse-engineering-binary-file-formats/README.md) (the ZPK format and its writer: this chapter's subject is that program), [Chapter 6](../06-working-in-ghidra/README.md) (Ghidra and its decompiler), [Chapter 8](../08-static-analysis/README.md) (static analysis). From Book 1: [Chapter 22 (Debugging)](../../../book_001/chapters/22-debugging/README.md) for the habit of keeping a log, and [Chapter 23 (Documentation)](../../../book_001/chapters/23-documentation/README.md) for writing things down so that someone else can use them.

**By the end of this chapter you can:**
- Say what a clean-room procedure is, what it is *for*, and what it does **not** do.
- Separate **facts about behaviour** (what a program does) from **expression** (how its authors wrote it), and say which of your artefacts are which.
- Keep a **provenance log**: who looked at what, when, with the file's hash, and have a program **audit** it against the rules.
- Measure **contamination** in a candidate implementation: decompiler artefacts, structural overlap with the analysed text, and shared literals, and read the numbers without over-reading them.
- Explain why a **behavioural test cannot tell** a clean implementation from a copied one.
- Write a **project boundary statement** before the work starts.

Parts I to V were about one question: *what does this program do?* Part VI is about the next one: *how do I write something that does the same, and be able to show where every part of it came from?* The second half of that sentence is the hard half. Writing a compatible program is easy to say and, for a small program, a day's work. Knowing afterwards that the program contains none of what you read while you were investigating (and being able to show it to someone who was not there) needs a method. The method has a name, **clean-room reverse engineering**, and this chapter explains its principles. [Chapter 29](../29-designing-a-clean-room-workflow/README.md) builds the workflow, [Chapter 30](../30-writing-behavioral-specifications/README.md) writes the specification that is its centre, and Chapter 32 is about the law.

**A boundary, said once and plainly.** This book does not give legal advice and this chapter is not a legal opinion. A clean-room procedure is a way of *keeping a record* and of *reducing the chance of copying by accident*. It does **not** by itself make a project lawful, and a project that skipped it is not thereby unlawful: contracts you have signed, the licence of what you studied, your country's rules on interoperability and on what you may do with a purchased copy, all sit on top of whatever you do technically. When the question is "may we?" the answer comes from a lawyer who knows your facts, not from a procedure in a book. Chapter 32 explains what to ask. Everything in the labs below is a program **we wrote** for the book, so there is nobody to infringe: the labs are about the *method*.

## 28.1 What a clean-room procedure is

The idea is old and simple: two groups, a wall, one document.

```text
   ANALYSIS ROOM                    THE WALL                IMPLEMENTATION ROOM
 +----------------------+     +---------------+       +------------------------+
 | the program, binary  |     |               |       | the specification      |
 | disassembly, Ghidra  |     |  one document |       | public documents       |
 | notes, experiments   | --> | crosses: the  | -->   | the implementer's own  |
 | traces, transcripts  |     |  SPECIFICATION|       | code and tests         |
 |                      |     |  (reviewed)   |       |                        |
 | people: analysts     |     |               |       | people: implementers   |
 +----------------------+     +---------------+       +------------------------+
          |                          |                           |
          +------ every file, every crossing, every reader: RECORDED --------+
```

The analysts study the program in any way they like (everything in Parts I to V is allowed here) and write down **what it does**: inputs, outputs, errors, formats, protocols. That description, the **specification**, is reviewed and only then passes the wall. The implementers never see the program, its disassembly, its decompiler output or the analysts' working notes; they see the specification, public documentation, and their own tests. What they write can then be shown to contain only what the specification and the public documents let them know.

Why do this at all?

- **Interoperability.** Many programs and formats exist only as a binary and a user base: an old file format, a device protocol, a driver for hardware whose vendor has gone. A second implementation lets the work continue.
- **Preservation.** The program will not run on the machines of 2040; a specification and a tested independent implementation will.
- **Diversity.** Two independent implementations disagree where one of them is wrong, and that is how bugs and ambiguities in a format get found. (Chapter 31 uses exactly this: differential testing.)
- **Clarity about provenance.** If someone later asks "where did this code come from?", the answer is a log, not a memory.

Notice what the procedure protects: **the implementer's independence**. It is an engineering control on *information flow*. It has costs (two roles, a review step, a specification that must be good enough to implement from) and it is worth them when independence matters. For a one-person weekend project nobody will ask about, a lighter version is fine; this chapter teaches the full version so you know what you are leaving out.

## 28.2 What may cross the wall: facts and expression

An observation of behaviour ("with `-2` the header's version byte is 2") is a **fact** about what the program does. The way the authors wrote the code that does it (their variable names, their loop structure, their comments, the order of their functions, even their bugs) is **expression**. Clean-room work lets facts cross and keeps expression behind the wall. (Where exactly the law draws that line is the lawyer's business, Chapter 32; the engineering rule is simply *only facts cross*.)

The artefacts of an investigation, sorted by that rule:

| Artefact | Kind (as `provlog.py` names it) | Fact or expression? | May the implementer see it? |
|---|---|---|---|
| The program (binary) | `binary` | the thing itself, containing both | no |
| A run transcript: command, input, output | `transcript` | facts (behaviour) | only through the specification |
| `objdump` listing, Ghidra disassembly | `disassembly` | the authors' code in another notation | **no** |
| Ghidra's pseudocode | `decompilation` | the authors' code in another notation | **no** |
| The analyst's working notes | `notes` | facts mixed with guesses, names, addresses | no |
| The specification (reviewed) | `spec` | facts, in your words | **yes** |
| Public standards and manuals (RFC, `man` pages) | `public-doc` | public | yes |
| The implementer's code | `code` | the implementer's own expression | (their own) |

```text
        THE PROGRAM                              WHAT MAY BE DESCRIBED
   +-----------------------+                  +--------------------------+
   |  what it DOES         |  ------------->  |  inputs -> outputs       |
   |  (behaviour: facts)   |   observation    |  formats, messages,      |
   |                       |                  |  exit codes, side effects|
   +-----------------------+                  +--------------------------+
   |  how it is WRITTEN    |  ---- X ------>  |  (stays in the analysis  |
   |  names, structure,    |   does not       |   room)                  |
   |  comments, bugs       |   cross          |                          |
   +-----------------------+                  +--------------------------+
```

Two rows deserve a second look. A **transcript** is behaviour, yet it goes through the specification rather than directly: the analyst picks which examples matter and writes them as *test cases* with a stated reason (Chapter 30). And **decompiler output** feels like "just a view" but is not: it is the authors' program re-expressed, with their control flow, their data layout, their quirks. The labs below show how much of it survives a "rewrite".

## 28.3 Lab: three implementations that all pass

The subject is the ZPK writer of [Chapter 24](../24-reverse-engineering-binary-file-formats/README.md) (`make` here builds it there, and adds a decompilation of it). Three candidate rewrites are in `candidates/`:

- `clean/zpkw_clean.c` was written from the format table of Chapter 24 and from watching `zpkw` run. It has never seen `zpkw`'s code.
- `tainted/zpkw_port.c` is what a hurried person produces: paste the decompiler's output of three functions into a file, fix the compile errors, write `main` by hand. Its header says so. It is the **contaminated example**: do not imitate it.
- `mixed/zpkw_mixed.c` is clean except for one function pasted "because it is only a CRC".

`compat.py` runs a candidate and the real writer side by side on 12 scenarios (one file or several, version 1 or 2, a run-length file, an empty file, a path with directories, a missing input, no arguments, ...) and compares the archive bytes, the standard error text and the exit status:

<!-- run: python3 -I compat.py candidates/clean/zpkw_clean.c candidates/tainted/zpkw_port.c candidates/mixed/zpkw_mixed.c -->
```text
$ python3 -I compat.py candidates/clean/zpkw_clean.c candidates/tainted/zpkw_port.c candidates/mixed/zpkw_mixed.c
zpkw_clean.c     12/12 scenarios identical to zpkw
zpkw_port.c      12/12 scenarios identical to zpkw
zpkw_mixed.c     12/12 scenarios identical to zpkw
```

All three are perfect: <!-- expect: python3 -I compat.py candidates/tainted/zpkw_port.c => 12/12 -->12 of 12 scenarios each. A compatibility test, however thorough, **cannot tell a clean implementation from a copied one**: behaviour is what both of them reproduce. (If your project's only evidence of independence is "it passes the tests", it has no evidence of independence.) Here are the checksum functions side by side. First what a person wrote from the specification:

<!-- listing: candidates/clean/zpkw_clean.c:36-46 -->
```c
/* CRC-32 (the zlib/PNG/gzip one), one bit at a time */
static uint32_t crc32_bits(const uint8_t *data, size_t n)
{
    uint32_t reg = ~0u;
    for (size_t i = 0; i < n; i++) {
        reg ^= data[i];
        for (int bit = 0; bit < 8; bit++)
            reg = (reg >> 1) ^ ((reg & 1) ? 0xEDB88320u : 0);
    }
    return ~reg;
}
```

and then what is in the pasted port, from the decompiler (two array expressions were edited so that it compiles):

<!-- listing: candidates/tainted/zpkw_port.c:16-36 -->
```c
uint FUN_00101380(byte *param_1,long param_2)

{
  uint uVar1;
  byte *pbVar3;
  byte *pbVar2;

  if (param_2 == 0) {
    uVar1 = 0xffffffff;
  }
  else {
    uVar1 = 0xffffffff;
    pbVar3 = param_1;
    do {
      pbVar2 = pbVar3 + 1;
      uVar1 = uVar1 >> 8 ^ DAT_00104040[(byte)((byte)uVar1 ^ *pbVar3)];
      pbVar3 = pbVar2;
    } while (param_1 + param_2 != pbVar2);
  }
  return ~uVar1;
}
```

Both compute CRC-32. The second says `FUN_00101380`, `param_1`, `uVar1`, `pbVar3`, `DAT_00104040`: names no human chose, which Ghidra makes up from addresses and types. They are a **fingerprint**, and a rewrite that has only been *renamed* can still be recognised, as the next section shows.

## 28.4 Lab: measuring contamination

`out/ref/zpkw.decomp.c` is what an analyst would have on screen: Ghidra's pseudocode of the two interesting functions of the stripped `zpkw` (made by `ghidra.sh` when you ran `make`). `similarity.py` compares candidates with it using three independent signals. Read its header (`sed -n 3,15p similarity.py`) before the numbers:

1. **Decompiler artefacts**: names such as `FUN_00101380`, `DAT_...`, `LAB_...`, `uVar1`, `param_2`, `local_55`, `undefined8`, and Ghidra's `/* WARNING` comments.
2. **Structural overlap**: both texts are turned into tokens, every identifier becomes `ID` (so renaming hides nothing), comments are dropped, and the score is the share of the candidate's 8-token windows that also occur in the reference.
3. **Shared literals**: long numbers present in both texts, minus a list of public constants (`public-constants.txt`) with the reason each is public.

```text
   decompiler text                        candidate source
   ---------------                        ----------------
   uVar1 = uVar1 >> 8 ^ T[..]   tokens:   ID = ID >> 8 ^ ID [ ... ]      <- identifiers become ID
          |                                      |
          v                                      v
   windows of 8 tokens  <------- how many windows are in BOTH? ------->  windows of 8 tokens
   + artefact names (FUN_, DAT_, uVar, param_, local_)   +  long numbers in both texts
        signal 2: structure                signal 1: fingerprints       signal 3: literals
```

<!-- run: python3 -I similarity.py out/ref/zpkw.decomp.c candidates/clean/zpkw_clean.c candidates/tainted/zpkw_port.c candidates/mixed/zpkw_mixed.c -->
```text
$ python3 -I similarity.py out/ref/zpkw.decomp.c candidates/clean/zpkw_clean.c candidates/tainted/zpkw_port.c candidates/mixed/zpkw_mixed.c
reference zpkw.decomp.c: 1480 distinct 8-token windows
candidate          windows shared  overlap  artefacts  shared non-public literals
zpkw_clean.c           895     35     3.9%          0  1700000000
zpkw_port.c           1154    389    33.7%        114  1700000000
zpkw_mixed.c           948    128    13.5%         25  1700000000
```

From this run: the clean file shares <!-- expect: python3 -I similarity.py out/ref/zpkw.decomp.c candidates/clean/zpkw_clean.c => 3.9% -->3.9% of its windows with the decompilation and has no artefacts; the pasted port shares <!-- expect: python3 -I similarity.py out/ref/zpkw.decomp.c candidates/tainted/zpkw_port.c => 33.7% -->33.7% and has <!-- expect: python3 -I similarity.py out/ref/zpkw.decomp.c candidates/tainted/zpkw_port.c => 114 -->114 artefacts; the mixed file sits between at <!-- expect: python3 -I similarity.py out/ref/zpkw.decomp.c candidates/mixed/zpkw_mixed.c => 13.5% -->13.5%. These are **measurements, not thresholds**. Nothing in this chapter says "below 5% is clean": the numbers depend on the reference, the window size and the style of the language, and the *meaning* comes from looking at which parts overlap. Add `--functions`:

<!-- run: python3 -I similarity.py out/ref/zpkw.decomp.c candidates/mixed/zpkw_mixed.c --functions -->
```text
$ python3 -I similarity.py out/ref/zpkw.decomp.c candidates/mixed/zpkw_mixed.c --functions
reference zpkw.decomp.c: 1480 distinct 8-token windows
candidate          windows shared  overlap  artefacts  shared non-public literals
zpkw_mixed.c           948    128    13.5%         25  1700000000
    make_table                  63 windows    0 shared    0%  artefacts 1
    crc32_of                    87 windows   79 shared   91%  artefacts 23
    pack_runs                   91 windows    0 shared    0%  artefacts 0
    le                          36 windows    0 shared    0%  artefacts 0
    be32                        35 windows    0 shared    0%  artefacts 0
    main                       596 windows   49 shared    8%  artefacts 0
```

One function is at <!-- expect: python3 -I similarity.py out/ref/zpkw.decomp.c candidates/mixed/zpkw_mixed.c --functions => 91% -->91%, the rest are at or near 0: that is what a pasted function looks like, and exactly what the tool is for. The per-function view also explains the clean file's 3.9%: its `main` overlaps by a few windows (`if (...) { ... return 2; }` sequences, `fopen`, `fseek`, `ftell`, `fread` in the order C makes you write them). Common idioms and the order of library calls are not copying; they are the shape of C programs. A score is a place to look, not a verdict.

**Two false alarms worth knowing.** The last column lists `1700000000` for every candidate, the clean one included. It is the default time stamp (Unix seconds in November 2023) that a ZPK version 2 entry gets when `ZPK_MTIME` is not set. It is shared because it is **observed behaviour**: [Chapter 24](../24-reverse-engineering-binary-file-formats/README.md) found it by running the writer, and the specification states it. A shared literal is explained when you can point at the *observation* that produced it. The other is the CRC-32 polynomial `0xEDB88320`, which the allow list hides: it comes from RFC 1952 and zlib and is in every CRC-32 anywhere. The skill is not "no overlap"; it is **explaining each overlap by a source that is not the analysed program**.

## 28.5 How copying sneaks in

Almost nobody in a clean-room project copies on purpose. It happens by these routes:

```text
  analysed material -----> your files
     decompiler names ---------------> variable and function names
     disassembly / source ------------> structure: order, loops, gotos
     strings in the binary -----------> messages and constants
     the program's own test data ------> your tests
     memory of all of it -------------> "I just know how it goes"
```


- **Names.** A variable called `local_55` or a function called `FUN_00101380` is a decompiler's name. So is a *good* name you took from a symbol table of the binary (`crc_table`): symbols are the authors' choices.
- **Comments and messages.** Comments from the analysed source (if it was ever seen), error strings copied because "they should be identical". A message *is* behaviour, so it may be copied **if the specification lists it** as observed (the `usage:` line of `zpkw` is in the specification excerpt of §28.6); a string you read only in the binary and never saw printed is not an observation.
- **Structure.** Same function breakdown, same order, same gotos, same loop shape: what the structural score sees. The renamed port in the challenge (§28.10) has *zero* decompiler artefacts and still overlaps by a third.
- **Constants and tables** that are not public (the default time stamp *is* observable; an internal table of magic numbers found only in the disassembly is not).
- **Test data.** Copying the original program's own test files or its sample data into your tests drags its expression along.
- **Bugs.** If your implementation reproduces a quirk that is not in the specification, ask how it got there. Section 28.9 (exercise 4) shows an edge case where independent implementations *disagree* with the original, which is what independence usually looks like.
- **Leftovers.** A pasted comment such as `/* WARNING: Removing unreachable block (ram,0x001012c3) */`, a variable called `local_55` in an otherwise clean file, a stray address. Challenge candidate `d` has these and scores low on overlap: the artefact count is what gives it away.
- **Memory.** An analyst who later turns implementer carries the code in their head. This is why roles are separate **people** where a project can afford it ([Chapter 29](../29-designing-a-clean-room-workflow/README.md)).

An honest note about this book. The author of this chapter, and by now you, have read `samples/zpkw.c` (the answer key, [Chapter 24](../24-reverse-engineering-binary-file-formats/README.md), §24.9). Nobody who has read it can be the *implementer* of a clean-room ZPK writer. The labs measure and illustrate; they do not certify. The running subject of Chapters 29 to 31 is a bounded behaviour of curl that this book does **not** reveal the code of, so that you can be a real analyst, or a real implementer, for it.

## 28.6 Lab: a provenance log

The wall in §28.1 is only as good as its record. `provlog.py` is a tiny provenance log: one JSON line per event, with the **role**, the **action** (observed, read, wrote, promoted, reviewed), the **kind** of artefact (the column of §28.2), the file's **sha256**, and a note. `prov_demo.sh` (run by `make`) builds a small project in `out/prov/`: an analyst observes a transcript and reads the decompilation, promotes a specification, a reviewer reviews it, the implementer reads it and writes code.

<!-- run: python3 -I provlog.py out/prov/log.jsonl list -->
```text
$ python3 -I provlog.py out/prov/log.jsonl list
  1 2026-01-15 analyst     observed transcript    764b3af8c6c5  transcript.txt  # usage line of the real writer, run with no arguments
  2 2026-01-15 analyst     read     decompilation 72df1086a1ad  zpkw.decomp.c  # to find the default time stamp
  3 2026-01-15 analyst     promoted spec          43dad15a5f42  spec.md  # the behaviour only: no names, no addresses
  4 2026-01-15 reviewer    reviewed spec          43dad15a5f42  spec.md  # read against the transcript
  5 2026-01-15 implementer read     spec          43dad15a5f42  spec.md
  6 2026-01-15 implementer wrote    code          23c0ac8f62c3  impl.c
```

```text
   analyst            reviewer             implementer
   promoted spec ---> reviewed spec ---->  read spec ---> wrote code
   (hash H)           (same hash H)        (same hash H)
        |                  |                    |
        +---- if the file changes, H changes: every record naming the old H is stale ----+
```

`verify` re-hashes every file; `audit` checks the rules of §28.2 (the implementer reads only `spec` and `public-doc`, and only a spec that an analyst promoted and a reviewer reviewed):

<!-- run: python3 -I provlog.py out/prov/log.jsonl verify && python3 -I provlog.py out/prov/log.jsonl audit -->
```text
$ python3 -I provlog.py out/prov/log.jsonl verify && python3 -I provlog.py out/prov/log.jsonl audit
OK         1 transcript.txt
OK         2 zpkw.decomp.c
OK         3 spec.md
OK         4 spec.md
OK         5 spec.md
OK         6 impl.c
audit: 6 records, no violations
```

Two things go wrong in the projects of this chapter, and the tools notice both. In `out/prov-tamper/` the specification was edited *after* it was reviewed (a line was appended): the hash no longer matches the records that name it.

<!-- run: python3 -I provlog.py out/prov-tamper/log.jsonl verify | grep -v '^OK' -->
```text
$ python3 -I provlog.py out/prov-tamper/log.jsonl verify | grep -v '^OK'
CHANGED    3 spec.md
CHANGED    4 spec.md
CHANGED    5 spec.md
```

(`verify` says `CHANGED` for records 3, 4 and 5, so the reviewer's approval and the implementer's reading are both of a document that no longer exists. The cure is a new promotion, review and reading.) In `out/prov-bad/` the implementer read a specification that nobody reviewed, and *also* read the decompilation "just to check the CRC":

<!-- run: python3 -I provlog.py out/prov-bad/log.jsonl audit -->
```text
$ python3 -I provlog.py out/prov-bad/log.jsonl audit
VIOLATION record 3: the implementer read a spec nobody reviewed (spec.md)
VIOLATION record 4: the implementer read a decompilation (zpkw.decomp.c)
```

An exit status of 1 means an audit failed; the second violation is the one that ends a clean-room claim. A log like this is only as honest as the people filling it in: it cannot see a person who reads something without recording it. It is a **record** and a **tripwire**, not a guarantee. That is why the chapter's last section keeps saying what the procedure does not do.

## 28.7 Project boundaries

Write the boundary before the work: what you are studying, what behaviour is in scope, what is out, which sources are allowed, which are forbidden, who holds which role, what you will publish, and who was asked about the law. `boundary-template.md` has those headings; `boundary.py` refuses a statement with a missing heading or an unfilled placeholder:

<!-- run: python3 -I boundary.py boundary-template.md -->
```text
$ python3 -I boundary.py boundary-template.md
unfilled placeholder in: Subject
unfilled placeholder in: Behaviour in scope
unfilled placeholder in: Behaviour out of scope
unfilled placeholder in: Sources allowed
unfilled placeholder in: Sources forbidden
unfilled placeholder in: Roles
unfilled placeholder in: Output and licence
unfilled placeholder in: Legal review
boundary: 8 problem(s)
```

`boundary-example.md` is a complete statement for the project of Chapters 29 to 31 (one bounded behaviour of curl):

<!-- listing: boundary-example.md -->
```markdown
# Project boundary statement: curl's `-r` option

## Subject
curl 8.23.0, the command-line tool, built as described in `book_002/case-study/PINNED.md` (static, HTTP and FILE only, gcc 15.2.0). The tarball's sha256 is recorded there. The subject of the project is **one option**, `-r` / `--range`.

## Behaviour in scope
What `-r ARG URL` makes the tool do, for `http://` and `file://` URLs: the request header it sends (name, value, position), what it writes to standard output for `file://`, its exit status and its messages for good and bad arguments, and what happens when the option is repeated or competes with `-H`.

## Behaviour out of scope
Everything else: other options, other schemes, redirects, resume (`-C`), multi-range responses (`multipart/byteranges`), TLS, proxies, the library API (`CURLOPT_RANGE`), performance. Anything found "on the way" is noted in the analysis room and left alone.

## Sources allowed
The running program as a black box (arguments in, bytes and exit status out); `curl --help`; the public manual page of curl 8.23.0 and RFC 9110 section 14 (range requests); our own captures against a local server.

## Sources forbidden
curl's source code, including anything copied from it into a bug report or a blog; decompilations or disassemblies of curl by anyone, including ours, after the specification has been promoted; any non-public document.

## Roles
Analyst: the person who runs the program, reads disassembly if they wish, and writes the specification. Implementer: a different person (or, for a solo reader, the same person *after* the specification is frozen, who then treats the analysis room as closed, and says so in the log). Reviewer: someone who reads the specification against the transcripts and signs it.

## Output and licence
The specification, test cases and an independent implementation, published with the book under the book's licence; nothing from curl's source or distribution is included.

## Legal review
Not asked: this is a teaching exercise on an open-source program whose licence permits study and reuse. A real project on a program with a restrictive licence or an end-user agreement would ask a lawyer before the work starts (Chapter 32).
```

<!-- run: python3 -I boundary.py boundary-example.md -->
```text
$ python3 -I boundary.py boundary-example.md
boundary: complete
```

Two lines in it are worth a comment. *Behaviour out of scope* is as important as *in scope*: it is what stops a bounded project from growing into the whole of curl. And *Legal review* says who looked, not that all is well; a clean-room procedure is a reason for a lawyer to be *more* comfortable, never a substitute for asking.

## 28.8 What a clean-room procedure does not do

- It does not **make a project lawful.** See the boundary at the top and Chapter 32.
- It does not **find copying** that happened outside the log. People lie, forget and peek. The tools here find *artefacts of* copying.
- It does not **prove independence** by passing tests (§28.3), by a low similarity score (§28.4), or by a clean audit (§28.6); each is one piece of evidence, and the three together are stronger than any one.
- It does not **replace judgement** about what is a fact. Whether a data layout is "just a fact" or "expression" in a particular case is not for a tool to decide.
- It does not **remove the cost**: a good specification takes longer than reading the code, and an implementation from it takes longer again. That cost is what independence buys.

## 28.9 Guided exercises

Each has a solution in `book_002/exercises/solutions/ch28/` and is re-derived by `check_ch28.py`.

1. **Fix the log.** Run `python3 -I provlog.py out/prov-bad/log.jsonl audit` and explain each violation in a sentence. Then write a script that builds a *corrected* log for the same project (the order of events that makes the audit pass, using only the files that are there) and show the audit pass. What did you have to *remove*, and what did you have to *add*?
2. **Which function?** Using `similarity.py --functions`, find the pasted function in `candidates/mixed/zpkw_mixed.c`. Replace it with your own checksum function written from the specification (RFC 1952 and the ZPK table say what is needed). Show: the compatibility test still passes, the artefact count is 0, and the overlap is below 10%.
3. **Whose number is it?** Both the clean and the pasted candidate print `1700000000` as a shared literal, and `0xEDB88320` is on the allow list. For each constant, show the *evidence outside the analysed program* that explains it: for the polynomial, a computation with Python's `zlib`; for the time stamp, an observation with the real writer. Where would you record each in the provenance log?
4. **An edge nobody specified.** `python3 -I compat.py --edge CANDIDATE...` adds six scenarios with `ZPK_MTIME` values the chapter never observed (`""`, `abc`, `12abc`, `4294967296`, `-1`, `" 7"`). Run it on `candidates/clean/zpkw_clean.c` and on `challenge/cand-c.py`. Which one disagrees with `zpkw`, on which values? What does the real writer do with `12abc`? What would the *specification* have to say for the Python version to be correct, and what does it say about "agreeing with the original on every input" as a goal?
5. **A boundary for ZPK.** Write `boundary.md` for a clean-room ZPK writer *by someone who has not read `zpkw.c`* (you have: say how that changes the roles). It must pass `boundary.py`.

## 28.10 Independent challenge: four candidates

`challenge/` holds four implementations of the ZPK writer, `cand-a.c`, `cand-b.c`, `cand-c.py` and `cand-d.c`. All four pass the compatibility test. Using `similarity.py`, `--functions`, and your eyes:

1. Which are contaminated by the decompilation, and what is the evidence for each? (Not all of the evidence is of the same kind.)
2. Which one is a **false alarm** that scores higher than you would like, and why is it still not evidence of copying?
3. For the contaminated ones, what would you ask their author, and what would you ask the project to do (replace the code, redo the review, re-run the log)?
4. Write your findings as a short report: one paragraph per candidate with its evidence and a confidence (certain / likely / unexplained).

Compare your report with `exercises/solutions/ch28/challenge-findings.md`.

## 28.11 Documentation exercise

A provenance log is built on file hashes. The GNU coreutils manual (the `sha256sum` section; also `man sha256sum`) documents the checking mode. Find:

1. What `--check` reads and what it prints for a file whose hash has changed, and the exit status of the whole command.
2. What `--ignore-missing` does when a listed file is absent, and what `--status` suppresses.
3. Verify all three by experiment on a scratch directory with two files, and say which of them the `verify` command of `provlog.py` mimics.

## 28.12 Summary

- A **clean-room procedure** separates an analysis room from an implementation room with one reviewed document, the specification, between them. It protects the **implementer's independence** and gives you a **record**; it does **not** make a project lawful (Chapter 32, and a lawyer).
- **Facts** about behaviour cross the wall; **expression** (names, structure, comments, decompiler output, the authors' bugs) does not.
- **Behaviour tests cannot tell** clean from copied: three implementations passed every scenario (§28.3). Evidence of independence comes from **provenance**, **measurement** and **review** together.
- Contamination has fingerprints: decompiler **artefacts**, structural **overlap** that survives renaming, shared non-public **literals**, leftovers. Each can be a false alarm; **explain every overlap by a source outside the analysed program**.
- A **provenance log** with hashes, roles and an audit is a tripwire, not a guarantee. Write the **project boundary** first.

**Carry forward.** [Chapter 29](../29-designing-a-clean-room-workflow/README.md) turns the wall into a workflow you can run and check: two rooms as directories, an airlock that lets only a reviewed specification through, and a check that proves the implementer's room is clean. [Chapter 30](../30-writing-behavioral-specifications/README.md) writes the specification for curl's `-r` option, with test cases from observations. Chapter 31 builds the implementation from it and tests it against the real program.
