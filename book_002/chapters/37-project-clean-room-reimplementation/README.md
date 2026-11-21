# Chapter 37 — Project 5: Clean-Room Reimplementation

<!-- diagrams: 2 -->

The first four capstones ended with a report. This one ends with a program: a reimplementation of a small tool, built so that you can show how it was built. Chapters 28 to 32 gave the principles, the workflow, the behavioural specification, the independent implementation and the legal and ethical limits
of this kind of work. Here you carry out the whole process once, on a tool small enough to finish: one that formats numbers.

You need Chapters 28 to 31 (the clean-room principles, workflow, specifications and implementation: this chapter uses their vocabulary and does not repeat them), [Chapter 35](../35-project-windows-application/README.md) and [Chapter 36](../36-project-undocumented-protocol/README.md)
(the project method: evidence log, numbered rules, rubric, differential testing). Setup: [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md).

By the end of this chapter you can:
- state the boundary of a reimplementation: what is reproduced, what is not, and what counts as success;
- keep a provenance log that records how every fact about the original was obtained, and a wall that stops anything but the specification from reaching the implementer;
- write a behavioural specification in numbered rules that each cite experiments, and test vectors derived from them;
- implement from the specification alone, test by differential testing, and review the process mechanically and by hand;
- say what the process proves and what it cannot, including when the people involved are not independent.

## 37.1 The brief

> *Client request.* Our reports are produced by `fmtnum`, a number formatter that we have in binary form only. Its licence does not let us ship it to our customers. We want our own tool that behaves the same: same output for the same input, same options, same exit status.
> We also want a file that shows how it was made, so that anyone can see which information about the original we used and which we did not.

Given: the stripped program `out/fmtnum`; the kit (`kit/`): templates for the specification and the logs, a handoff checklist, a review checklist, `try.sh` (run the original on chosen lines), `copycheck.py` (a mechanical test for copied code) and
`review_provenance.py` (a mechanical test of the logs). The original's source is `samples/fmtnum.c`: it exists because the book needs an answer key. **In a real clean-room project nobody on the implementing side may see it**, and here you do not open it until the end.

Safety. `fmtnum` reads standard input and writes standard output. It touches no file and no network. It was written for this book.

```text
   the wall
   ------------------------------------------------------------------------------------------
   ANALYST                       the wall                         IMPLEMENTER
   runs the original,       --  spec.md + vectors.tsv  ---->      reads only the package,
   logs every experiment        (nothing else crosses)            writes the program,
   writes spec.md                       ^                         never runs the original
          ^                             |                                  |
          |                       questions in writing,                    v
          |                       answers become spec rules          the program (source)
          |                                                                |
          +------------------ TESTER runs both programs on the same inputs <+
                              REVIEWER reads the logs and the copy check; neither writes the code
   The analyst never sees the implementer's code; the implementer never sees the original, its code or its disassembly.
```

## 37.2 Set up

```sh
cd book_002/chapters/37-project-clean-room-reimplementation
make        # builds out/fmtnum (stripped), out/fmtnum_key (the answer key, unstripped) and two working directories
```

The two desks of the exercise. The analyst's desk holds the original and the empty logs; the implementer's desk is empty, and stays empty until the handoff:

<!-- run: ls -R out/analyst out/implementer -->
```text
out/analyst:
fmtnum
handoff
provenance.tsv
spec.md

out/analyst/handoff:

out/implementer:
```

The logs have one fixed shape, a tab-separated table, so that a script can check them:

<!-- run: cat kit/provenance-template.tsv -->
```text
id	role	kind	source	rule	what	note
E1	analyst	experiment	binary (black box)	F?	the exact command and what the program printed
```

A first look at the original (this is the analyst's first experiment, for the log):

<!-- run: kit/try.sh -- 1234567 -5 abc -->
```text
args:
  in:  [1234567]
  in:  [-5]
  in:  [abc]
  out: [1,234,567]
  out: [-5]
  out: [?]
  exit: 1
```

<!-- run: out/fmtnum -h 2>&1; echo "exit $?" -->
```text
usage: fmtnum [-s SEP] [-d DEC] [-p PLACES] [-w WIDTH] [-n] [-z]
exit 0
```

## 37.3 Who does what

This book is read by one person. A real project has at least three, and the process only works if the roles are kept apart. When you are alone, **keep them apart in time and in place**: do the analyst's work in `out/analyst`, write the package, then change desk (`cd out/implementer`)
and from that moment behave as someone who has never seen the original. Write the implementer's log as you go; the reviewer's work is done last, from the logs, with a clear head.

| Role | May use | Writes | Must never |
|---|---|---|---|
| Analyst | the original as a black box (running it); documentation | provenance log, `spec.md`, `vectors.tsv` | show the implementer anything but the package |
| Implementer | `spec.md`, `vectors.tsv` | the program, the implementer's log | run the original; read its source, disassembly or decompilation |
| Tester | both programs | the compatibility report | change the specification or the code |
| Reviewer | all the logs, the package, the code | the review record | write code for the project |

## 37.4 Rules of the project

1. **Boundary first.** The scope statement (what is reproduced, what is not, what success means) comes before the first experiment.
2. **Observe by experiment.** The analyst uses the original as a black box. A rule that cannot cite an experiment is an opinion, and does not enter the specification.
3. **One door.** The package is exactly `spec.md` and `vectors.tsv`. Questions go through the analyst in writing, and the answer becomes a rule.
4. **Log everything.** Each experiment, each handoff, each test, each copy check. Logs are written when things happen, not afterwards.
5. **Mechanical checks, then human review.** A script can count and compare; only a person can ask whether the process was honest.
6. **Say what you did not do.** Every report ends with what was not tested, not compared, not guaranteed.

## 37.5 Guided exercises

The seven milestones are the seven exercises. A solution for each is in `book_002/exercises/solutions/ch37/` (`exN-answer.md`) together with the reference package: `spec.md`, `provenance.tsv`, `vectors.tsv`, `implementer/`, `compat-report.md`, `review-record.md`.

1. **The boundary (M1).** Write the scope statement: what is reproduced (interface, inputs, outputs, errors, exit status), what is not (speed, internals, behaviour you will not test), what success means in numbers you can check, and what each role may use. Keep it to half a page.
2. **The analyst's experiments (M2).** In `out/analyst`, learn what `fmtnum` does: try the options, the inputs it accepts and refuses, the limits on both sides of every edge. Use `kit/try.sh`; log every experiment in `provenance.tsv` (id, command, what happened).
   Aim for forty experiments and two surprises: behaviour that no usage text would mention.
3. **The specification and the vectors (M3).** Write `spec.md` from `kit/spec-template.md`: numbered rules, each citing experiments; a "Not tested" section. Produce `vectors.tsv` from the experiments (arguments, input, output, exit status).
   `python3 kit/review_provenance.py spec.md provenance.tsv implementer-log.tsv` checks the citations once you have all three files.
4. **The handoff (M4).** Tick `kit/handoff-checklist.md`; copy exactly the two files of the package to `out/implementer/`; enter the handoff in the log. From now on you are the implementer.
5. **Implement from the specification only (M5).** Any language. Write the program, with a log of what you decided from which rule. If a rule is unclear, write the question down and send it back to the analyst desk: do not "just check how the original behaves".
6. **Compatibility and differential testing (M6).** As the tester: run the vectors; then send the same random lines and the same random argument lists to both programs and compare standard output, **standard error** and exit status. Decide how the generator will find the edges, and write down what it cannot find.
   A difference is a finding for the analyst: new experiment, new or corrected rule, then new code.
7. **Provenance review and deviations (M7).** Run `kit/copycheck.py` with the original's source as the reference and your program as the candidate, and `kit/review_provenance.py`; answer `kit/review-checklist.md` question by question; list every deviation and what you did about it. Write the disclosure: who actually did which role.

## 37.6 Independent challenge

**The complete package.** Everything of exercises 1 to 7, in one directory that a stranger could review: scope statement, provenance log, specification, vectors, implementer's log, program, compatibility report, review record, deviation list, disclosure.
If you can, swap with someone: they implement from your `spec.md`, you test their program; their differences are the verdict on your specification.

## 37.7 Milestones and their products

```text
   milestone                 product                              check
   ----------------------------------------------------------------------------------------------
   1 boundary                scope statement                      a number you can measure
   2 experiments             provenance.tsv                       each row re-runnable
   3 specification           spec.md, vectors.tsv                 every rule cites experiments
   4 handoff                 the package (two files)              handoff checklist, logged
   5 implementation          program + implementer's log          sources: spec and vectors only
   6 compatibility           compat-report.md                     differential test, counts, edges
   7 review                  review-record.md, deviations         copycheck, log review, disclosure
```

## 37.8 The rubric (20 points)

| Points | What earns them |
|---|---|
| 2 | Boundary: scope, non-goals, a success criterion that can be measured; roles and permitted sources |
| 4 | Experiments: re-runnable, one hypothesis each, both sides of every limit; the surprises found |
| 3 | Specification: numbered, each rule cites experiments, observed vs inferred marked, "Not tested" section, no implementation detail |
| 2 | Handoff: exactly the package; checklist; logged |
| 3 | Implementation: from the specification only; the log shows the decisions; questions went through the analyst |
| 3 | Compatibility: vectors, random lines **and** random argument lists, standard error included, generator and its limits described |
| 2 | Review and honesty: copy check run and interpreted; disclosure of who did what; statement of what the process does not guarantee |
| 1 | Deviation list: complete, each with a decision |

## 37.9 What a clean-room process does and does not do

A clean-room process produces *evidence* about how a program was made: which information crossed which wall. It can make a claim of independence credible, and it can expose accidental copying. It cannot make a reimplementation lawful. Whether you may reimplement, publish, or sell is decided by law and licence,
which differ between countries and between contracts; Chapter 28 discusses what the procedure is meant to show, and Chapter 32 the legal and ethical boundaries (copyright, licences that restrict reverse engineering, interoperability exceptions, disclosure). **This chapter is not legal advice.** When money, a product or a dispute is involved, ask a lawyer before you start, not after.
Three things the chapter's own tooling cannot do: it cannot show that the implementer never looked (a log is what people write), it cannot find copied *ideas* (only copied text: `copycheck.py` has false positives for idiomatic code and no sight of what it was not given), and it cannot tell you whether the behaviour you reproduced is protected.
The reference solution of this chapter is the plainest example: see its disclosure.

## 37.10 Documentation exercise

The C library's `printf("%.2f", 2.675)` prints `2.67`; `fmtnum -p 2` prints `2.68` for the same text. Read what the manual page of `printf` says about rounding with `%f`, then read the documentation of Python's `decimal` module on `ROUND_HALF_EVEN`, and explain the difference with an experiment of your own.
Why would "just use printf" have produced a different program? Solution: `doc-answer.md`.

## 37.11 Summary and what to carry forward

- A reimplementation is judged by its evidence: the logs, the wall, the checks, and the honesty of the report, as much as by the code.
- Specifications come from experiments; each rule cites them. The surprises (here: lines split at 255 characters, digits dropped after the 190th) are what separates a compatible tool from a plausible one.
- Differential testing finds what you did not think to ask, within the limits of its generator. Say what the generator cannot find.
- Copy checks find copied text, not copied ideas; an implementer who knows the original writes it again. The reference solution shows this: its first version was flagged by the check, and the author of both programs was the same person.
- Nothing here is legal advice.

This is the last capstone of Book 2.
