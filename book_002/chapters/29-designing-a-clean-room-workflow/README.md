# Chapter 29 — Designing a Clean-Room Workflow

<!-- diagrams: 5 -->

**Prerequisites:** Book 2, [Chapter 28](../28-clean-room-principles/README.md) (the principles, `provlog.py`, `boundary.py`: this chapter uses them), [Chapter 9](../09-dynamic-analysis-with-gdb/README.md) (observing a running program), [Chapter 14](../14-system-and-library-interfaces/README.md) (what a program does at its edges). From Book 1: [Chapter 22 (Debugging)](../../../book_001/chapters/22-debugging/README.md) for keeping a log while you work.

**By the end of this chapter you can:**
- Turn the principles of Chapter 28 into a **directory layout and a procedure** that a team (or one careful person) can follow.
- Define the **behaviour to reproduce** before analysing, and record **observations** as evidence with an identifier.
- Run an **airlock**: a program that lets a document leave the analysis room only if it passes a lint and is later signed by a reviewer, and that builds the **implementer's package**.
- Prove, as far as a program can, that the implementer's directory holds **no analysed material**, and know exactly **where those checks are blind**.
- Run a **review** at a milestone and read its verdict.
- Say what to do when the team is **one person**.

A clean-room principle is easy to agree with and easy to break at three in the afternoon when the implementation will not match and the answer is on the other screen. A **workflow** is what makes the principle survive that moment: the rules are physical (a directory the implementer does not have), mechanical (a program that refuses a leaky document) and recorded (a log). This chapter builds that workflow on a small project, from nothing, and runs it end to end.

The project is a *bounded behaviour of curl*, the running case study of Book 2: what the tool does with **`-r ARG`** (the range option) when it makes an HTTP request. It is small enough to finish and has real edge cases. Chapter 30 extends its specification (to `file://`, to repeated options, to `-H`) and Chapter 31 builds the implementation. **This book does not show curl's source for this behaviour**: the analysis uses the program as a black box, and the disassembly of one function appears only as an artefact that stays in the analysis room. If you want to be a real analyst or a real implementer for it, do not go and read `tool_getparam.c` or `lib/range.c` first.

As in Chapter 28: this is **not legal advice**, and nothing here makes a project lawful by itself. The boundary statement of the project (the one of Chapter 28, section 28.7) names the sources that are allowed and the ones that are not, and a real project would have a lawyer read it. Chapter 32 covers the legal side.

## 29.1 The workflow on one page

```text
                                  PROJECT/
   BOUNDARY.md   what, where, who          provenance.jsonl   who touched what, with hashes
   +------------------------+    +-----------------+    +--------------------+
   | analysis/              |    |  spec/          |    | impl/  (+ package) |
   |  subject/ transcripts/ | -> |  (the AIRLOCK:  | -> |  the implementer's |
   |  disasm/ notes/        |    |   promoted and  |    |  code and tests    |
   |  drafts/               |    |   reviewed only)|    |                    |
   +------------------------+    +-----------------+    +--------------------+
        analyst works here          airlock.py               implementer works
        (anything goes)             lint -> promote          from the exported
                                    sign (reviewer)          package only
                                    export (to the package)
                  review.py (any time): boundary, log, audit, spec files, impl
```

Seven steps, which the rest of the chapter does in order:

1. **Set up** the layout and the boundary (29.2).
2. **Define the behaviour** to reproduce: a list of questions (29.3).
3. **Observe** and record, with identifiers (29.4).
4. **Draft** the specification in the analysis room (29.5).
5. **Promote** it through the airlock; a reviewer **signs** it (29.6).
6. **Export** the package; the implementer works only from it (29.7).
7. **Review** the implementation against the rules (29.8).

## 29.2 The layout

`cr_init.py` creates the skeleton. It is a few lines; the point is that the rooms are **directories with a contract**, and that the contract is written down in one docstring:

<!-- run: python3 -I cr_init.py out/layout-demo && find out/layout-demo | sort -->
```text
$ python3 -I cr_init.py out/layout-demo && find out/layout-demo | sort
created out/layout-demo (9 directories, BOUNDARY.md from the template)
out/layout-demo
out/layout-demo/analysis
out/layout-demo/analysis/disasm
out/layout-demo/analysis/drafts
out/layout-demo/analysis/notes
out/layout-demo/analysis/subject
out/layout-demo/analysis/transcripts
out/layout-demo/BOUNDARY.md
out/layout-demo/impl
out/layout-demo/public
out/layout-demo/public/SOURCES.txt
out/layout-demo/review
out/layout-demo/spec
```

- `analysis/` is **room A**: the subject, transcripts, disassembly, working notes and *drafts* of the specification. Anything goes here (Chapters 8 to 14), and nothing leaves except through the airlock.
- `spec/` is the **airlock's output**: only documents that passed `airlock.py promote`, and that a reviewer later signed.
- `public/` holds public documents the implementer may read (RFCs, manual pages, the program's own `--help` text), with where each came from in `SOURCES.txt`.
- `impl/` is **room B**, the implementer's code and tests. In practice the implementer works in an *exported package* (29.7), not in this directory of the project.
- `BOUNDARY.md` starts as the template of Chapter 28 and must be complete (checked by `boundary.py`) before the work starts; for the project below it is `boundary-example.md` of Chapter 28.

## 29.3 Define the behaviour to reproduce

Write the questions before the experiments. For `-r` in HTTP requests:

- What header does the tool send for a given ARG, and where in the request?
- Is ARG changed? Is it checked? What happens with a malformed ARG?
- What if ARG is empty? What does the user see, and what is the exit status?

A question is **observable** (a transcript can answer it) or it is not (then it is out of scope or an assumption, labelled as such). Version 0 of the project asks only the three above; Chapter 30 adds `file://`, repeated `-r`, and `-H`. Note what is *not* a question: "how does curl implement this?". That is a question about expression. The workflow exists to keep it out of the specification.

## 29.4 Record observations

An observation is a command, an input, an output and a date, kept in a file with an identifier. `observe.py` runs `curl -r ARG` for nine arguments against a recording server on `127.0.0.1` and prints what the server received and what the tool said (all this is in `analysis/transcripts/` of the project as **T1**):

<!-- run: python3 -I observe.py ../../case-study/out/stripped/src/curl -->
```text
$ python3 -I observe.py ../../case-study/out/stripped/src/curl
$ curl -r '0-9' URL
  header : Range: bytes=0-9
  status : 0
$ curl -r '5-' URL
  header : Range: bytes=5-
  status : 0
$ curl -r '-7' URL
  header : Range: bytes=-7
  status : 0
$ curl -r '0-4,10-14' URL
  header : Range: bytes=0-4,10-14
  status : 0
$ curl -r '5' URL
  header : Range: bytes=5-
  status : 0
$ curl -r 'abc' URL
  header : Range: bytes=abc
  status : 0
$ curl -r '9-0' URL
  header : Range: bytes=9-0
  status : 0
$ curl -r '1-2-3' URL
  header : Range: bytes=1-2-3
  status : 0
$ curl -r '' URL
  header : (none)
  stderr : curl: option -r: blank argument where content is expected
  stderr : curl: try 'curl --help' for more information
  status : 2
```

From this run, eight arguments produce a request with exactly one `Range:` header and exit status 0; `5` becomes `bytes=5-` (a lone number gains a minus sign); `abc`, `9-0` and `1-2-3` are sent as typed (the tool does no checking); and the empty argument produces no request, two lines on standard error and exit status 2. **These are facts about behaviour, and they are all version 0 of the specification will say.**

Three habits that make observations usable later:

- **Identifier and provenance.** T1 is named, hashed and logged (`observed transcript`); the specification cites "T1", the reviewer can re-run it.
- **Tool and version.** The header of a real transcript says which build was run. Here the case study pins curl 8.23.0 ([`PINNED.md`](../../case-study/PINNED.md)).
- **Raw before interpreted.** Keep the raw transcript, and write interpretations separately in the notes. The notes are expression; the transcript is evidence.

## 29.5 Draft the specification in the analysis room

The analyst also read a disassembly (the function that parses a range for `file://` URLs, kept as `analysis/disasm/range.s`) and wrote working notes with names and addresses in them. Those stay in the analysis room: they are the analyst's thinking. The **specification draft** is a separate document that says only what was observed, in the analyst's words:

<!-- listing: demo/drafts/range-spec-v0.md -->
```markdown
# curl -r (the range option): behaviour, version 0 (HTTP requests only)

Subject: curl 8.23.0, the command-line tool. Scope: what `-r ARG URL` makes the tool send for an `http://` URL, and how it fails on a bad argument.
Evidence: transcript T1 (nine runs of the tool against a recording server).

| id | rule |
|---|---|
| R1 | With `-r ARG`, the request carries one header line `Range: bytes=VALUE` (observed in all eight accepted cases). |
| R2 | VALUE is ARG unchanged, with one exception (R3). Examples: `0-9` gives `bytes=0-9`; `-7` gives `bytes=-7`; `0-4,10-14` gives `bytes=0-4,10-14`. |
| R3 | If ARG consists only of decimal digits, VALUE is ARG followed by a minus sign: `5` gives `bytes=5-`. |
| R4 | There is no validation: `abc`, `9-0` and `1-2-3` are sent exactly as typed (`bytes=abc`, `bytes=9-0`, `bytes=1-2-3`) and the exit status is 0. |
| R5 | If ARG is empty, no request is made. Standard error gets two lines: `curl: option -r: blank argument where content is expected` and `curl: try 'curl --help' for more information`; the exit status is 2. |

Not covered (version 0): `file://` URLs, repeated `-r`, `-r` together with `-H`, other methods, multi-range responses. Assumed, not observed: nothing.
```

Look at what it does *not* contain: a function name, an address, an instruction, a structure layout. Each rule can be checked against T1 by someone who has never seen the program's code. Chapter 30 is about writing these well; here the point is what happens to a draft next.

## 29.6 The airlock

`airlock.py` is the only way out of the analysis room, and it does three jobs. **`lint`** refuses a draft that quotes the program: disassembly lines, instructions, decompiler names, program addresses, paths into the analysis room and any internal name listed in `internal-names.txt`. **`promote`** copies a clean draft into `spec/` and logs "analyst promoted spec". **`sign`** is the reviewer's step, logging "reviewer reviewed spec" for the file's *current* hash. **`export`** builds the implementer's package from the specification files that were promoted **and** reviewed **and** unchanged since, plus `public/` and the boundary. `story.sh` runs the whole story (it rebuilds `out/project/` from nothing, and silently performs the analyst's work of §29.4 and §29.5 first):

<!-- run: ./story.sh -->
```text
$ ./story.sh
$ python3 -I cr_init.py out/project
created out/project (9 directories, BOUNDARY.md from the template)

$ python3 -I airlock.py lint out/project/analysis/drafts/range-spec-leaky.md
line 6: an instruction: 8ac50: endbr64
line 7: an instruction: 8ac54: push r14
line 8: an instruction: 8ac56: push rbx
line 11: a decompiler name: param_1
line 3: an internal name of the subject: Curl_range
lint: 5 problem(s)
[exit status 1]

$ python3 -I airlock.py promote out/project out/project/analysis/drafts/range-spec-leaky.md
line 6: an instruction: 8ac50: endbr64
line 7: an instruction: 8ac54: push r14
line 8: an instruction: 8ac56: push rbx
line 11: a decompiler name: param_1
line 3: an internal name of the subject: Curl_range
airlock: REFUSED range-spec-leaky.md (5 problem(s))
[exit status 1]

$ python3 -I airlock.py promote out/project out/project/analysis/drafts/range-spec-v0.md
airlock: promoted range-spec-v0.md

$ python3 -I airlock.py export out/project out/package-early
airlock: NOT exported spec/range-spec-v0.md (promoted=True, reviewed=False)
airlock: exported 0 spec file(s) [] + public/ + BOUNDARY.md to out/package-early

$ python3 -I airlock.py sign out/project range-spec-v0.md checked against T1
airlock: range-spec-v0.md signed

$ python3 -I airlock.py export out/project out/package
airlock: exported 1 spec file(s) ['range-spec-v0.md'] + public/ + BOUNDARY.md to out/package

$ find out/package -type f | sort
out/package/BOUNDARY.md
out/package/public/curl-help-range.txt
out/package/public/SOURCES.txt
out/package/spec/range-spec-v0.md

$ python3 -I review.py out/project out/project/impl
PASS  boundary statement complete
PASS  provenance: every recorded file unchanged
PASS  audit: roles obeyed the rules
PASS  spec files: 1 in spec/, each promoted and reviewed at its current hash
PASS  impl: no analysed material found
VERDICT: PASS
```

Read it as a play in five acts. A **leaky draft** (it quotes the first instructions of the function and a decompiler parameter name, and uses the function's name) is *refused*, with the lines that stopped it. The **clean draft** is promoted. An **early export**, before the reviewer has signed, sends nothing (the hash must have been promoted *and* reviewed). After **`sign`**, the export sends one file. The **package** holds exactly four files: the specification, the public text, its list of sources and the boundary. Finally the implementer's code goes through the **review** (29.8), which passes.

Two honest remarks about the lint. It is a **net with holes**: `0x8ac50` (five hex digits) did not trip the address rule, and a draft that says "the function first checks a flag in the connection structure" passes it. A person describing the *structure* of the code in prose is exactly what the lint cannot see, and what the reviewer is there for (exercise 2). And it errs on the side of refusing: a spec that needs to show a header of sixteen bytes writes them as a *table*, not as an `xxd` dump.

## 29.7 The implementer's package, and who the implementer is

The implementer works from the **package** (`out/package/` in the story): the specification, the public documents, the boundary, and an empty place for code. They do not get `analysis/`, and that is not a promise: the package is *constructed* from the project and does not contain it. For people in different accounts on one machine the rooms can also be separated by permissions (`chmod -R go-rwx analysis` and a different user for the implementer; see the documentation exercise), or by different repositories or machines. Each of those protects against **another** person; none protects against the same person remembering.

**When the team is one person** (the usual case for this book's readers), the roles are *phases*:

```text
   time ---------------------------------------------------------------------------->
   | ANALYST phase        | freeze + sign | IMPLEMENTER phase                       |
   | analysis/ open       | promote,      | analysis/ CLOSED (moved away, logged)   |
   | transcripts, notes   | sleep, review | work from the package only              |
   +----------------------+---------------+-----------------------------------------+
                                             a missing fact: STOP, go back to the
                                             analyst phase, re-promote, re-sign, re-export
```


1. Do all analysis. Write the specification. Freeze it (promote, then have someone else, or yourself after a night's sleep, review it against the transcripts, and sign).
2. **Close the analysis room**: move `analysis/` out of the directory you will work in (or off the machine), say so in the log, and do not open it again for this project. If the implementation needs a fact it does not have, the question goes **back to the analyst phase**: reopen, observe, update the specification, re-promote, re-sign, re-export. That is slower than looking at the disassembly. It is also the whole point.
3. Implement from the package. You will remember things. That is why a one-person project is a weaker claim than a two-person one, and the log should say it is one person.

## 29.8 Checking the implementer's room

`implcheck.py` takes the project and the implementer's directory and runs five checks: **copies** (byte-identical files from the analysis room, or containing bytes of the subject), **disassembly** (lines that look like it), **decompiler names**, **subject bytes** (any run of twelve or more bytes written as hex that occurs in the subject binary), and **subject strings** (a string literal of sixteen or more characters that occurs in the subject but in no specification or public document). The clean implementation first:

<!-- run: python3 -I implcheck.py out/project demo/impl-clean -->
```text
$ python3 -I implcheck.py out/project demo/impl-clean
implcheck: demo/impl-clean: clean
```

Then four implementations that went wrong in four ways (`out/variants/` is made by `story.sh`; the other two are in `demo/`):

<!-- run: python3 -I implcheck.py out/project out/variants/impl-copied; python3 -I implcheck.py out/project out/variants/impl-comment; python3 -I implcheck.py out/project demo/impl-ids; python3 -I implcheck.py out/project demo/impl-strings -->
```text
$ python3 -I implcheck.py out/project out/variants/impl-copied; python3 -I implcheck.py out/project out/variants/impl-comment; python3 -I implcheck.py out/project demo/impl-ids; python3 -I implcheck.py out/project demo/impl-strings
copy: range.s is identical to analysis/disasm/range.s
disassembly: range.s: 46 line(s) that look like disassembly, the first at line 5: 8ac50: endbr64
implcheck: out/variants/impl-copied: 2 finding(s)
disassembly: range_impl.py: 3 line(s) that look like disassembly, the first at line 2: # 8ac50: endbr64
implcheck: out/variants/impl-comment: 1 finding(s)
decompiler names: range_impl.py: FUN_0018ac50, local_28, param_1
subject bytes: range_impl.py:8: 12+ bytes that occur in curl: f3 0f 1e fa 41 56 53 48 83 ec 38 64
implcheck: demo/impl-ids: 2 finding(s)
subject string: range_impl.py:23: "range end/step overflow" occurs in curl and in no allowed document
implcheck: demo/impl-strings: 1 finding(s)
```

- `impl-copied` has the analyst's disassembly file sitting next to the code ("for reference"): a byte-identical copy and <!-- expect: python3 -I implcheck.py out/project out/variants/impl-copied => 46 line(s) -->46 lines of disassembly.
- `impl-comment` is the clean program with three disassembly lines in a comment at the top.
- `impl-ids` has a function called `FUN_0018ac50`, a parameter `param_1`, a variable `local_28` and a twelve-byte signature of the function's first instructions written as `bytes.fromhex(...)`.
- `impl-strings` is clean except for one error branch whose message, `range end/step overflow`, appears in the binary and in no document the implementer was given: nothing the implementer was allowed to know says the tool ever prints it.

```text
   what the files show           implcheck sees?     what could still be there
   -------------------           ---------------     -------------------------
   a copied file                 yes (hash)          a retyped copy
   disassembly lines             yes (patterns)      a description in prose
   FUN_ / param_ names           yes                 names changed, shape kept
   hex bytes of the subject      yes                 the same bytes in base64 or xor
   strings only the binary has   yes                 a message learned from the notes
   what the implementer READ     no                  anything, if it is not logged
```

The checks are **blind** in at least four ways, and you should know them before you trust a PASS. It cannot see structure that has been **paraphrased** (a function with the same shape and different names and no pasted bytes); `similarity.py` of Chapter 28 helps there, and a human reading helps more. It cannot see bytes that were **re-encoded** (a base64 string of the signature; exercise 4). It cannot see **memory**. And it only looks at files, not at what the implementer *read* and did not write down; that is the log's job, and the log is only as honest as its authors. The honest summary is the one in Chapter 28: a PASS means no evidence was found.

The review runs these checks together with the log checks and the boundary check:

<!-- run: python3 -I review.py out/project demo/impl-clean -->
```text
$ python3 -I review.py out/project demo/impl-clean
PASS  boundary statement complete
PASS  provenance: every recorded file unchanged
PASS  audit: roles obeyed the rules
PASS  spec files: 1 in spec/, each promoted and reviewed at its current hash
PASS  impl: no analysed material found
VERDICT: PASS
```

and on a deliberately broken one, `demo/impl-ids`:

<!-- run: python3 -I review.py out/project demo/impl-ids -->
```text
$ python3 -I review.py out/project demo/impl-ids
PASS  boundary statement complete
PASS  provenance: every recorded file unchanged
PASS  audit: roles obeyed the rules
PASS  spec files: 1 in spec/, each promoted and reviewed at its current hash
FAIL  impl: no analysed material found
        decompiler names: range_impl.py: FUN_0018ac50, local_28, param_1
        subject bytes: range_impl.py:8: 12+ bytes that occur in curl: f3 0f 1e fa 41 56 53 48 83 ec 38 64
        implcheck: demo/impl-ids: 2 finding(s)
VERDICT: FAIL
```

**A review at a milestone** (when the specification is frozen; when the implementation first passes the compatibility tests; before release) should include, besides the program: (1) is every observation behind a rule re-runnable? (2) does any rule say *how* rather than *what*? (3) are all differences from the original listed as deviations (Chapter 31)? (4) does the log have every promotion, review and reading? (5) who reviewed, and were they independent of the analyst? The program answers parts of (4); the rest is reading.

## 29.9 When the record drifts

Two ways a good project goes bad without anybody doing anything wrong. **Drift**: a file named in the log is edited, so the log's hash is stale (the *tamper* case of Chapter 28; here an edited spec is no longer exportable, and the review fails on it). **Gaps**: a document is dropped into `spec/` by hand, bypassing the airlock, or a reading is not logged. The independent challenge below is a project with exactly such problems.

## 29.10 Guided exercises

Each has a solution in `book_002/exercises/solutions/ch29/` and is re-derived by `check_ch29.py`.

1. **Count the records.** After `story.sh`, which records are in `out/project/provenance.jsonl` and in what order? Which of them are *required* for `review.py` to pass, and which are the analyst's own bookkeeping? What would `review.py` say if you deleted the reviewer's record?
2. **A leak the lint misses.** Write a draft that **passes** `airlock.py lint` but should not cross the wall (for example: describe the shape of the code in prose). Show that it passes. Then propose a lint rule that would catch *your* leak and show that it triggers; say what false alarms your rule would cause on `range-spec-v0.md`.
3. **Edit after review.** In a copy of the project, append one line to `spec/range-spec-v0.md` after it was signed. What does `export` do? What does `review.py` say? What is the minimum set of steps to get back to a state that exports?
4. **Evade the checker, then catch it.** Write an implementation variant that carries the 12-byte signature of `impl-ids` in a way `implcheck.py` does not detect, and show that it passes. Then say which *other* control would catch it (hint: what is a signature of function bytes doing in a program that implements a specification?).
5. **A better audit.** `provlog.py audit` decides by the *kind* label a person typed. Write `pathaudit.py LOG` that decides by the *path*: no `implementer` record may name a path under `analysis/`. Show that it catches a record that mislabels the analyst's notes as a `spec`.

## 29.11 Independent challenge: an audit

`python3 mkchallenge.py` (run by `make`) builds `out/challenge/`: the finished project of the story, broken in **four** ways without telling you where. Using `review.py`, the log, `provlog.py list`, `implcheck.py` and your eyes:

1. Find all four problems and say, for each, which control caught it and what a person would have had to do to cause it.
2. For each, say what the project must do to recover (which records, which files, which steps).
3. Which problem would the review **not** have caught if the log had been kept honestly but the files had not been compared? (Hint: one of them is only visible by comparing a file with the log.)
4. Write the review report you would sign: what you checked, what you found, what you could not check.

Compare with `exercises/solutions/ch29/challenge-findings.md`.

## 29.12 Documentation exercise

The rooms of §29.7 can be separated by file permissions. In `man 1 chmod` (or the GNU coreutils manual) find:

1. What `chmod -R go-rwx DIR` does to the group and others, and what the capital `X` in `chmod -R a+rX DIR` does that a lower-case `x` does not.
2. What happens to a directory that has `r` but not `x` for its reader, and the reverse; which of the two lets you read a file whose name you know?
3. Verify both by experiment in a scratch directory (as yourself, `os.access` or `cat` is enough), and state what this protects and what it does not (it does not stop the *owner*, and it does not stop a person who remembers).

## 29.13 Summary

- A workflow makes the principles physical (rooms as directories and an exported **package**), mechanical (**lint**, **promote**, **sign**, **export**, **implcheck**) and recorded (the **log**).
- Define the **behaviour to reproduce** as observable questions; record observations as **named, hashed transcripts**; keep raw evidence apart from interpretation.
- The **airlock** passes only reviewed documents, at their reviewed hash. Its lint is a net with holes; the reviewer reads for structure described in prose.
- `implcheck.py` finds copies, disassembly, decompiler names, pasted subject bytes and strings the implementer could not have known. It is **blind** to paraphrase, re-encoding and memory: a PASS means **no evidence found**.
- A **one-person** project is a weaker claim: close the analysis room, send questions back to the analyst phase, and say in the log that it is one person.

**Carry forward.** [Chapter 30](../30-writing-behavioral-specifications/README.md) writes the specification itself: the rule table, edge cases, error behaviour, and **test cases derived from observations** that a program can run against both the original and, in Chapter 31, the independent implementation.
