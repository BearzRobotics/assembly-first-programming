# Chapter 30 — Building an Independent Implementation

<!-- diagrams: 3 -->

**Prerequisites:** Book 2, Chapter 23 (binary file formats) and Chapter 24 ([network protocols](../24-reverse-engineering-network-protocols/README.md): its client and server written from a specification are this chapter's method in small), and Chapters 27, 28 and 29 of this part (clean-room principles, the clean-room workflow, behavioural specifications). From Book 1, [Chapter 22, debugging](../../../book_001/chapters/22-debugging/README.md), and the habit of tests that can fail.

**By the end of this chapter you can:**
- Implement a program from a behavioural specification alone, and keep a **rule number** on every line of code that exists because of a rule.
- Turn a specification into **test cases** whose expected results are observations of the original, not opinions.
- Run **differential tests**: the same generated inputs through the original and your program, every difference attributed to a feature, then reduced to a small input by hand or by a **minimiser**.
- Run **crash fuzzing** against both programs.
- Decide, for each difference, between *fix the implementation*, *fix the specification*, *replicate the quirk* and *deviate on purpose*, and write the decision in a **deviations log**.
- **Test the tests**: introduce deliberate faults (mutants) and see whether your harness notices.
- Keep an **implementation record** that says what the code was built from, what it was tested with, and what is not covered.

Chapter 29 ended with a specification. A specification is a claim, and the original is the only judge of it. This chapter is about the loop that tests the claim and builds the program that satisfies it. Nothing in it needs the original's code: only its behaviour.

**What I did here, and what that does and does not prove.** The original (`tabfmt`) is a small C program I wrote for this chapter. I also wrote the specification, both implementations and every test. So the *procedure* below is real (the implementation was written from the specification; the original was only run, never read or disassembled while implementing), but the *independence* is not: one person who knows the answer cannot show that a stranger would reach it. The challenge in §30.15 is where you supply the independence. I say so again in the implementation record, where the claim belongs.

## 30.1 Roles and the loop

Chapter 28's workflow separates the people who *observe* the original from the people who *write* the replacement. Here are the roles and what travels between them:

```text
   ANALYST                      SPECIFICATION               IMPLEMENTER
   runs the original,   --->    rules R1, R2, ...    --->   writes the program
   reads the results            (what, never how)           from the rules only
        ^                                                          |
        |                                                          v
   TESTER  <---------------------------------------------   the implementation
   runs original and implementation on the same inputs;
   reports differences as inputs and outputs, never as the original's code
```

The tester is the one who may run both programs side by side. What the tester hands back is a *case* (arguments, input, the two outputs). If a difference shows that the specification is wrong or silent, the analyst changes the specification and the loop goes round again. This chapter goes round twice: specification version 1 (a first draft) and version 2.

## 30.2 The original and its first specification

`tabfmt` aligns separator-delimited text into columns. `make` builds the original (`out/tabfmt`, stripped; `samples/tabfmt.c` is the answer key and is not shown). A table with a header, and the same table right-aligning its numbers and underlining the header:

<!-- run: ./out/tabfmt < samples/parts.tsv -->
```text
$ ./out/tabfmt < samples/parts.tsv
part      qty  note
bolt      120  zinc
washer    7
lock nut  -3   nylon insert
```

<!-- run: ./out/tabfmt -r -H < samples/parts.tsv -->
```text
$ ./out/tabfmt -r -H < samples/parts.tsv
part      qty  note
--------  ---  ------------
bolt      120  zinc
washer      7
lock nut   -3  nylon insert
```

The first specification, written from a first round of experiments, has nine rules:

<!-- listing: spec/tabfmt-spec-v1.md:5-16 -->
```text
- **V1-1** `tabfmt [-s C] [-w N] [-r] [-H] [FILE]`; each option is a separate word. Without FILE it reads standard input.
- **V1-2** The input is text, one line per row. Lines are separated by newlines.
- **V1-3** A row is split into fields at the separator character (default TAB; `-s C` changes it). Fields may be empty.
- **V1-4** The width of a column is the length of its longest field, in characters. Cells are padded with spaces on the right and separated
  by two spaces. Spaces at the end of a line are removed. Rows with fewer fields than the table has columns are treated as having empty cells.
- **V1-5** An empty line is copied through as an empty line and does not affect the widths.
- **V1-6** `-w N` cuts fields longer than N characters to N-1 characters followed by `~`. `-w 0` means no limit.
- **V1-7** `-r` right-aligns the columns in which all cells (outside the header) are whole numbers, optionally negative.
- **V1-8** `-H` treats the first line as a header and prints a rule of `-` characters under it, one group per column, separated by two spaces.
- **V1-9** Errors go to standard error. A missing file: `tabfmt: NAME: No such file or directory`, status 1. Wrong usage (unknown option,
  an option without its argument, a separator that is not one character): status 2. A line longer than 4096 characters:
  `tabfmt: line N is too long` and status 3.
```

It is a good first draft: short, readable, mostly right. It is also wrong in three places and silent in many. Finding out where is the chapter.

> **Look it up.** `man 3 getopt` documents the option-parsing conventions the original follows (`-w5` and `-w 5`, bundled options, options after the file name, `--`). Rule R1 of version 2 depends on them. `man 1 column` is the nearest standard tool; §30.16 compares it with `tabfmt`.

## 30.3 Implementing from the specification

The implementer gets `spec/tabfmt-spec-v1.md` and nothing else, not even the sample outputs above. The result is `impl/tabfmt_v1.py`. It reads each rule literally, as an implementer must: "in characters" means decode and count characters, "text" means decode, "all cells are whole numbers" means an empty cell is not one, "longer than 4096" means `> 4096`. Two excerpts show what literal reading produces:

<!-- listing: impl/tabfmt_v1.py:41-54 -->
```python
    try:
        raw = sys.stdin.buffer.read() if name in (None, "-") else open(name, "rb").read()
        text = raw.decode("utf-8")                    # the spec says: characters, so decode
    except OSError as e:
        die(name + ": " + os.strerror(e.errno), 1)

    lines = text.split("\n")
    if lines[-1] == "":
        lines.pop()
    rows = []
    for n, line in enumerate(lines, 1):
        if len(line) > 4096:
            die("line %d is too long" % n, 3)
        rows.append(None if line == "" else line.split(sep))
```

Three decisions are in those lines, and none of them is wrong *given the specification*: the input is decoded as UTF-8 (the specification says characters), a line of more than 4096 characters is an error, and the file is opened without a thought for what a directory is. The implementer's job is faithful reading. Whether the reading was right is not the implementer's question, and that is why the loop has a tester.

## 30.4 Tests derived from the specification

Every rule of the specification deserves at least one case, and the *expected result is recorded from the original*, not typed in by hand: an expectation I type is my opinion about the original, and the original is the judge. `cases/cases.py` lists 55 cases, each tagged with the rule it exercises; `record_cases.py` runs them through the original and stores the results in `cases/expected.json`; `conform.py` runs any implementation against them. The original passes its own cases (a sanity check on the harness, not on the original):

<!-- run: python3 -I conform.py ref -->
```text
$ python3 -I conform.py ref
55 cases, 0 failed
```

Version 1 does not:

<!-- run: python3 -I conform.py impl/tabfmt_v1.py -->
```text
$ python3 -I conform.py impl/tabfmt_v1.py
FAIL sep-bundled        R1  differs in: rc, out, err
FAIL opt-bundle         R1  differs in: rc, out, err
FAIL opt-dashdash       R1  differs in: rc, out, err
FAIL opt-w-glued        R1  differs in: rc, out, err
FAIL opt-w-dash         R1  differs in: rc, out, err
FAIL two-files          R2  differs in: rc, out, err
FAIL directory          R5  differs in: rc, err
FAIL limit-4096         R7  differs in: rc, out, err
FAIL limit-cr           R7  differs in: rc, out, err
FAIL limit-nul          R7  differs in: rc, out, err
FAIL crlf               R8  differs in: out
FAIL cr-only-line       R8  differs in: out
FAIL nul-mid            R9  differs in: out
FAIL nul-first          R9  differs in: out
FAIL utf8-width         R12  differs in: out
FAIL invalid-utf8       R12  differs in: rc, out, err
FAIL w-negative         R13  differs in: rc, out, err
FAIL w-junk             R13  differs in: rc, out, err
FAIL w-trailing         R13  differs in: rc, out, err
FAIL right-empty        R16  differs in: out
55 cases, 20 failed
```

Twenty of 55 fail. The cases are tagged with version 2's rules (R5, R7, R8, ...), so the list already reads as a list of what version 1's specification lacks: options (R1, R2), a directory as input (R5), the length limit (R7), carriage returns (R8), NUL bytes (R9), byte widths (R12), the `-w` value (R13), empty cells in a numeric column (R16). The cases come from a person who has read version 2; a first-time reader would not have written all 55 from version 1, and that is the point of the next section: a harness that *generates* inputs finds what nobody thought to write.

## 30.5 Differential testing

`difftest.py` builds random cases from a seed, runs the original and an implementation on each, and compares three things: the exit status, standard output and standard error, byte for byte. Each generated case carries at most one *special feature* chosen by the generator (a NUL byte, a carriage return, a line near the length limit, a multi-byte character, options written in unusual styles, a directory as the file, an empty cell in a numeric column, a blank header, a junk width), so a difference can be attributed. The loop looks like this:

```text
    seed --> generator --> case (argv, stdin, feature tag)
                              |
              +---------------+----------------+
              v                                v
        original  --> (status, out, err)    implementation --> (status, out, err)
              \                                /
               +-------------- == ------------+
                               |
              equal: count it | different: keep the case, group by tag
```

Version 1 against the original, 500 cases from seed 1:

<!-- run: python3 -I difftest.py --seed 1 --count 500 --impl impl/tabfmt_v1.py -->
```text
$ python3 -I difftest.py --seed 1 --count 500 --impl impl/tabfmt_v1.py
difftest: seed=1 cases=500
feature     cases differ  status
plain         181     13  UNEXPLAINED
optstyle       33     25  UNEXPLAINED
wbad           21     19  known deviation D1
usage          25     11  UNEXPLAINED
filearg        28      8  UNEXPLAINED
cr             39     20  UNEXPLAINED
nul            24     24  UNEXPLAINED
utf8           25      9  UNEXPLAINED
badutf8        31     31  UNEXPLAINED
limit          28     14  UNEXPLAINED
emptycell      39     20  UNEXPLAINED
hdrblank       26      1  UNEXPLAINED
unexplained differences: 176
```

Read the table before the cases. Every special feature produces differences. The `plain` row is not empty either, and neither is `hdrblank` (blank first line): 13 and 1 differing cases. All 14 of them use `-r`. In six of them the difference disappears when I fill the empty cells in with text; I did not take the other eight apart (rows with fewer fields than the table, which have the same effect on version 1's reading of "all cells", are the likely cause). So the generator found, without being aimed at it, the empty-cell rule that `emptycell` aims at. The table says *where* to look; it does not say *why*. To see the why, look at one difference per feature.

```text
   a difference found by the harness      one case, 40 lines, 300 bytes
                  |                              |
                  v                              v
          the minimiser removes pieces   --->   a case you can read in one line
          while the two programs still disagree
```

## 30.6 From a difference to a reading: the minimiser

A 300-byte failing input is a bad place to think. `ddmin.py` keeps removing lines, then bytes, as long as the two programs still disagree (a simplified delta debugging; Zeller and Hildebrandt, "Simplifying and Isolating Failure-Inducing Input", IEEE Transactions on Software Engineering 28(2), 2002: I cite it from memory of the bibliographic data and did not fetch it). Three examples, each a real difference between the original and version 1.

A file with Windows line endings, three lines:

<!-- run: printf 'abc\tx\r\nd\te\r\nfgh\ti\n' | python3 -I ddmin.py -->
```text
$ printf 'abc\tx\r\nd\te\r\nfgh\ti\n' | python3 -I ddmin.py
reduced input: b'\r'
ref : (0, b'\n', b'')
impl: (0, b'\r\n')
```

One carriage return. The original removes a trailing `\r` from a line (rule R8; here that leaves a blank line); version 1 keeps it and prints it. The specification never mentions carriage returns: a **specification gap**.

A file with a NUL byte in its first line:

<!-- run: printf 'ab\0cd\tx\nlonger\ty\n' | python3 -I ddmin.py -->
```text
$ printf 'ab\0cd\tx\nlonger\ty\n' | python3 -I ddmin.py
reduced input: b'\x00'
ref : (0, b'\n', b'')
impl: (0, b'\x00\n')
```

One NUL byte. The original treats NUL as the end of the line's content (R9); version 1 keeps it. A **gap** again, but a different sort: this is a *quirk*. A C program that keeps lines as strings cannot hold a NUL, and the program's author may never have intended the behaviour. Whether to copy it is a decision, not a fact (§30.8).

A table with an empty cell in a column of numbers, right-aligned:

<!-- run: printf '1\tx\n\ty\n22\tz\n' | python3 -I ddmin.py --argv=-r -->
```text
$ printf '1\tx\n\ty\n22\tz\n' | python3 -I ddmin.py --argv=-r
reduced input: b'1\n\t\n22'
ref : (0, b' 1\n\n22\n', b'')
impl: (0, b'1\n\n22\n')
```

Three lines are left: a `1`, an empty cell, a `22`. The original ignores empty cells when deciding that a column is numeric; version 1 reads "all cells are whole numbers" literally, and an empty cell is not a whole number. This is a **specification error**: version 1 says something false, and the implementation followed it faithfully.

One more, to show how a minimiser can mislead. The input `café` in a table, minimised:

<!-- run: printf 'caf\xc3\xa9\t1\nab\t22\n' | python3 -I ddmin.py -->
```text
$ printf 'caf\xc3\xa9\t1\nab\t22\n' | python3 -I ddmin.py
the two programs agree on this input
```

The reduction ended at the single byte `\xa9`, the second half of the `é`, and the "difference" is that version 1 *crashes* on it (status 1, a traceback on standard error, which the harness does not show) while the original prints it. That is a different failure from the one we started with (the widths differ because the original counts bytes and version 1 counts characters). The minimiser follows *any* difference, and a smaller input may have slid to another bug. When two failures hide in one input, minimise with a test that names the kind of difference you want.

## 30.7 The boundary that was not where the specification said

One class of difference needs no minimiser, only a careful look. Version 1's specification says "longer than 4096 characters". Where does the original's limit sit?

<!-- run: python3 -I boundary.py -->
```text
$ python3 -I boundary.py
line               reference  version 1  version 2
4095 bytes         status 0   status 0   status 0
4096 bytes         status 3   status 0   status 3
4097 bytes         status 3   status 3   status 3
4095 + CR          status 3   status 0   status 3
```

The original rejects a line of 4096 bytes, so the limit is 4095, and the limit is counted on the raw bytes, *before* a trailing carriage return is removed (the last row). The first draft said "longer than 4096" because the experiments used a 5000-byte line. Off-by-one boundaries are specification errors that experiments with round numbers cannot find; the generator finds them because it aims a share of its lines at 4094 to 4097 bytes.

## 30.8 Fuzzing, and what to do with a difference

A differential test asks "do they agree?". A crash fuzz asks a different question: "does either one die?" `fuzz.py` flips, inserts and deletes bytes in the inputs of the 55 cases and looks for a status that is not 0 to 3 (a signal) or a traceback:

<!-- run: python3 -I fuzz.py --impl impl/tabfmt_v1.py -->
```text
$ python3 -I fuzz.py --impl impl/tabfmt_v1.py
fuzz: seed=7 inputs=400
ref  crashes: 0
impl crashes: 171
  154 x UnicodeDecodeError     first: seeded from w-cut, argv=['-w', '4'], input=b'a\xcb\tbcdegg\x0bhi\nxy\tz\n'
  17 x ValueError             first: seeded from w-junk, argv=['-w', 'abc'], input=b'abcdef\x02'
```

The original survives all 400 inputs. Version 1 dies 171 times, in two ways: the decode error on any input that is not valid UTF-8, and the `ValueError` of `int("abc")`. Both are **implementation bugs** in the plain sense (a program must not end in a traceback on a user's input), and neither was in the specification.

A word on a case the harness did *not* find: a crash in the *original*. If it had, the question would be the same as for any quirk. A crash is a behaviour, but not one worth replicating; the specification would record "the original fails on X" and the implementation would handle X properly. That is a deviation, and §30.9 shows how to keep it honest.

Every difference now falls into one of four kinds, and each kind has a different remedy:

```text
   difference found                   whose fault?              remedy
   ------------------------------------------------------------------------------------------
   crash, traceback, wrong output     the implementation        fix the code (the specification
   that the specification covers                                was right)
   specification says something       the specification         fix the specification, then the
   false (limit 4096; "all cells")                               code; add the case
   specification is silent            the specification         observe, decide, write the rule
   (CR, NUL, directory, options)                                (R5, R8, R9 ...)
   the original does something odd    the original              decide: replicate it, or deviate
   (bytes not characters; NUL)                                   on purpose; log the decision
```

The decisions of the last row are the delicate ones. Replicating makes the replacement a drop-in; deviating makes it better and breaks whoever relied on the oddity. Neither is free, so neither is silent.

## 30.9 The deviations log

`deviations.md` has one entry per decision. Each entry says what the original does, the evidence (a case or a command), the decision, the reason, the risk and the test. The one deliberate deviation of this chapter:

<!-- listing: deviations.md:5-12 -->
```text
## D1: `-w` with a value that is not a plain integer (deviation)

- **Reference:** reads the value with C `atoi`: `-w abc` is 0 (no limit), `-w 3x` is 3, `-w " 3"` is 3. No error.
- **Evidence:** cases `w-junk`, `w-trailing`, `w-space`.
- **Decision:** deviate. `tabfmt.py` rejects anything that is not an optional sign and digits: status 2, message `tabfmt: bad width`.
- **Reason:** a typo such as `-w 3x` silently doing something else hides the mistake; the specification (R13) records the reference's behaviour so that the choice is visible.
- **Risk:** a script that relied on `-w abc` meaning "no limit" fails with status 2 instead of working.
- **Test:** `deviations.json` (D1): the three cases expect status 2; `difftest.py` reports the tag `wbad` as a known deviation, not as a failure.
```

The deviation is written down twice. `deviations.md` is for people. `deviations.json` is for the harness: it names the three cases that must now give the documented answer (`conform.py` applies it) and the generator's tag that `difftest.py` reports as a *known* difference rather than a failure. A deviation nobody told the tests about is indistinguishable from a bug, and a tool that hides differences without a record is worse than one that fails.

The log also records the quirks that were *replicated* (D2 to D4: NUL, bytes, the 4095 limit) and one thing deliberately left open (D5, the `POSIXLY_CORRECT` environment variable). A quirk that is copied still needs an entry: next year somebody will "fix" it.

## 30.10 Version 2

The second specification adds what the differences showed: seventeen rules where version 1 had nine. Its first rules are the ones version 1 could not have known, the invocation, the exit statuses and the messages:

<!-- listing: spec/tabfmt-spec.md:7-20 -->
```text
## Invocation

- **R1** `tabfmt [-s C] [-w N] [-r] [-H] [FILE]`. Options follow the conventions of GNU `getopt(3)`: `-w5` and `-w 5` are the
  same, `-rH` is `-r -H`, an option may come after FILE, and `--` ends the options. The option letters are `s` and `w` (each
  takes an argument), `r` and `H`. An option argument is whatever follows, even if it starts with `-`. The `POSIXLY_CORRECT`
  environment variable is not specified.
- **R2** Input is FILE, or standard input when FILE is absent or is `-`. More than one FILE is a usage error.
- **R3** Exit status: 0 success; 1 FILE could not be opened; 2 usage error; 3 a line is too long.
- **R4** Messages go to standard error, exactly (`NAME` is FILE as given, `N` a decimal number, `X` one option letter):
  `tabfmt: separator must be one character`, `tabfmt: bad width`, `tabfmt: option -X needs an argument`,
  `tabfmt: unknown option -X`, `tabfmt: too many arguments`, `tabfmt: NAME: REASON` (REASON is the C library's `strerror` text,
  for example `No such file or directory`), `tabfmt: line N is too long`. Options are processed from left to right and the
  first error ends the program, before FILE is opened.
- **R5** FILE that exists but is a directory is read as empty input (no output, status 0).
```

`impl/tabfmt.py` is the implementation of version 2. It was written from those rules, and it carries the rule numbers it implements in comments (R7, R8, R9 on the three lines that matter most):

<!-- listing: impl/tabfmt.py:86-96 -->
```python
    raw_lines = data.split(b"\n")                    # R6
    if raw_lines[-1] == b"":
        raw_lines.pop()
    rows = []
    for n, raw in enumerate(raw_lines, 1):
        if len(raw) >= MAXLINE:                      # R7
            die("line %d is too long" % n, 3)
        if raw.endswith(b"\r"):                      # R8
            raw = raw[:-1]
        raw = raw.split(b"\0", 1)[0]                 # R9
        rows.append(None if raw == b"" else raw.split(opts["sep"]))   # R10, R11
```

Then the same three tests, in the same order. The 55 cases (D1's three cases expect the documented deviation, which `conform.py` applies for any program except version 1):

<!-- run: python3 -I conform.py -->
```text
$ python3 -I conform.py
55 cases, 0 failed
```

The differential test, the same seed and number of cases as for version 1:

<!-- run: python3 -I difftest.py --seed 1 --count 500 -->
```text
$ python3 -I difftest.py --seed 1 --count 500
difftest: seed=1 cases=500
feature     cases differ  status
plain         181      0  ok
optstyle       33      0  ok
wbad           21     21  known deviation D1
usage          25      0  ok
filearg        28      0  ok
cr             39      0  ok
nul            24      0  ok
utf8           25      0  ok
badutf8        31      0  ok
limit          28      0  ok
emptycell      39      0  ok
hdrblank       26      0  ok
unexplained differences: 0
```

No unexplained difference, and the one known deviation is listed as such. And the crash fuzz:

<!-- run: python3 -I fuzz.py -->
```text
$ python3 -I fuzz.py
fuzz: seed=7 inputs=400
ref  crashes: 0
impl crashes: 0
```

**What this result is worth.** Version 2 reaching zero differences on the first try is not luck: the differences had all been understood and written into the rules before version 2 was coded, so it was a test of the reading, not a discovery. I ran three more seeds with 1,500 cases each (seeds 2, 3 and 4, not pinned: they take under a minute apiece) and got zero unexplained differences each time. That says the *generator's* space is covered. It says nothing about what the generator cannot produce: tables wider than four columns, inputs of many megabytes, a file that is a pipe or a device, an unreadable file. Write that limit down; §30.12 has the place.

## 30.11 Testing the tests

A harness that finds nothing might be sound or might be blind. The test of a test is a *mutant*: a copy of the implementation with one deliberate fault. If the harness says "no difference", it is blind to that fault. `mutants.py` makes nine, takes each through the generator (always the same seed) and reports the first case that exposes it:

<!-- run: python3 -I mutants.py -->
```text
$ python3 -I mutants.py
limit off by one             caught by case 169 (limit)
CR not removed               caught by case  13 (cr)
NUL ignored                  caught by case   5 (nul)
width ignores -w             caught by case   3 (badutf8)
rule drops last column       caught by case   3 (badutf8)
header counts as data        caught by case 287 (badutf8)
empty cell breaks numeric    caught by case  27 (cr)
-w 1 gives empty cell        caught by case  19 (plain)
equivalent: split once or all SURVIVED 700 cases
9 mutants, 1 survived
```

Eight real faults are caught, some by the third case, one only by the 287th, which is a hint about how thin the generator is on the "header is not data" rule (R16, R17). The ninth mutant is *equivalent*: `split(b"\0", 1)[0]` and `split(b"\0")[0]` give the same first piece, so no test can tell them apart. Surviving mutants are of two kinds, equivalent ones and the ones that show a hole. You have to look at each to know which.

The same idea applied to the 55 cases of §30.4 gives a different answer. Run the cases alone against nine mutants (`--conform`), and they catch eight. Against three *harder* mutants (an implementation that removes every trailing carriage return, one that treats a lone `-` as a number, one that strips tabs at the end of a line), they catch none:

<!-- run: python3 -I mutants.py --conform --harder -->
```text
$ python3 -I mutants.py --conform --harder
all trailing CRs removed     SURVIVED the cases
a lone - is a number         SURVIVED the cases
any whitespace trimmed at the end SURVIVED the cases
3 mutants, 3 survived the cases
```

Exercise 1 asks you to write the cases that kill them.

## 30.12 The implementation record

The last product is not code. It is a record of what the code was made from, tested with, and not tested with. `make_record.py` generates `records/tabfmt-v2.md` from the current files: it names each file with its sha256, lists the sources of information, runs the tests and copies the results, lists the deviations and the known limits. The hashes matter: a record that does not say *which* files it describes describes nothing, and `check_chapter.py` fails when a file changes without the record being regenerated. The part of the record that holds the test results:

<!-- listing: records/tabfmt-v2.md:22-27 -->
```text
## 3. Test results at this version

- `conform.py`: 55 cases, 0 failed
- `difftest.py --seed 1 --count 300`: unexplained differences: 0
- `fuzz.py --count 200`: ref  crashes: 0 / impl crashes: 0
- `mutants.py --conform`: 9 mutants, 1 survived the cases (the survivor is the equivalent mutant)
```

Notice the sentence in section 2 of the record about who did what. A record states what was done, not what would have been better; if one author did every role, it says so, and a reader decides what that is worth. The template for you to fill in is `records/template.md` (exercise 6).

## 30.13 The same method for a file format and a protocol

`tabfmt` is a command-line program, but the loop is the one Chapters 23 and 24 already used for formats and protocols; there the "implementation" is a parser or a builder, or a client or a server, and the differential test compares *bytes*.

For a file format: Chapter 23's specification of ZPK produced `zpk.py`, a strict parser and builder, written without the writer's source. Its differential test runs random file sets through the original writer and through `zpk.build` and demands identical bytes, then flips every single bit of one archive and demands that the parser reject each one:

<!-- run: python3 -I ../23-reverse-engineering-binary-file-formats/fuzz_zpk.py -->
```text
$ python3 -I ../23-reverse-engineering-binary-file-formats/fuzz_zpk.py
pass  300 random archives: zpk.build gives the same bytes as the real writer
pass  300 random archives: zpk.parse gives the files back
pass  every single-bit change to a 227-byte archive is rejected (454 changes)
pass  the archive from the wild parses (method 2 = zlib)
```

For a protocol: Chapter 24's `kvpserver.py` and `kvpclient.py` were written from the KVP specification, and the chapter pairs them in all four ways with the original `kvd` and `kvc`. Both sides produce identical bytes on twelve probes and one hundred and twenty random sessions. I did not re-run that here: it uses TCP ports 18401 to 18403 and Chapter 24's own test runs it, so the number belongs to that chapter. What carries over from `tabfmt` is the discipline: every difference is a gap, an error, a quirk or a bug, and each has its remedy.

Two limits specific to formats and protocols. A *reader* has to reject what the original rejects, or an invalid file will be accepted by one program and refused by another, and that difference is itself a compatibility problem (the single-bit test above exists for this reason). And an implementation that *produces* output has to stay inside what the original *accepts*: a parser that accepts more than the original is one thing, a writer that emits something the original refuses is another, and the second is a bug even if the first is a feature.

## 30.14 Guided exercises

Each has a solution in `book_002/exercises/solutions/ch30/`, re-derived by `check_ch30.py`.

1. **Kill the mutants.** `python3 mutants.py --conform --harder` lists three faults the 55 cases miss. Write three cases (a Python file with a `CASES` list in the format of `cases/cases.py`) that kill them, and check with `python3 conform.py --extra YOURFILE` and `python3 mutants.py --conform --harder --extra YOURFILE`. Why does a case that kills a mutant belong in the suite even though the real implementation already passes?
2. **Classify.** For each of these differences between the original and version 1, say whether it is an implementation bug, a specification gap, a specification error or a quirk to decide on: a carriage return, a NUL byte, a 4096-byte line, `é` in a table, an empty cell with `-r`, a directory as FILE, `-rH`, a second file argument. Reduce each with `ddmin.py` where that makes sense, and say what the rule in version 2 is.
3. **Minimise a big case.** `out/big.in` is a 300-line table. Version 1 and the original disagree on it. Reduce it with `ddmin.py`, say what the smallest input is and which rule it points at.
4. **A decision, written down.** What does the original do for `-w 2147483647`, `-w 2147483648`, `-w 4294967296`, `-w 4294967297`, `-w 99999999999`? Explain it from `atoi` and a 32-bit `int`, decide whether to replicate or deviate, and write the entry `D6` for `deviations.md`. What would `deviations.json` need?
5. **Fuzz.** Run `fuzz.py` against version 1 and find the *smallest* input and the smallest argument list that make it crash in each of the two ways. Does the original crash on them?
6. **A record.** Fill in `records/template.md` for `impl/tabfmt_v1.py` and specification version 1: what the information came from, the test results you obtained by running the three tests above, the deviations (none) and the known limits (a lot). The checker verifies the file hashes and the failure count.

## 30.15 Independent challenge: write your own

Write `tabfmt` in another language (C, Rust or Zig; Python is taken) from `spec/tabfmt-spec.md` only, without opening `samples/tabfmt.c`, `impl/tabfmt.py` or the disassembly of `out/tabfmt`. It must pass `conform.py` (give the path of your program: it takes a command) and `difftest.py --impl` for at least 1,000 cases from a seed of your choice with no unexplained difference, and you must add a `deviations.md` for anything you chose to do differently. Then run `mutants.py` against *your* program's test cases and report what survives. The solution in `exercises/solutions/ch30/challenge-tabfmt.c` is a C implementation of version 2; it is also written by me, from the specification and from knowing what the tests check, so treat it as a working example, not as evidence of independence.

## 30.16 Documentation exercise

`man 1 column` (util-linux) is the closest standard tool: `column -t -s "$(printf '\t')"` aligns a tab-separated table. Find in its manual page what it does with empty lines, with invalid multibyte sequences and with the separator between columns, and verify each by experiment against `tabfmt`. Record the version you tested (`column --version`) and any place where the manual and the behaviour do not agree.

## 30.17 Investigation report (template)

For each implementation: **what it reproduces (the specification and its version); the information it was built from, and what it was *not* built from; who did which role; the tests (cases, differential tests with seeds and counts, fuzz, mutants) and their results; every deviation and replicated quirk, with its reason; what the tests cannot reach; the hashes of the files the record covers.** §30.12 is the model.

## 30.18 Summary

- An implementation from a specification is only as good as the specification, and the original is the only judge of that. Tests whose expectations are *observations of the original* keep the judge honest.
- A differential harness finds what nobody thought to write down. Attribute every difference to a feature, then reduce it to one line. A minimiser can slide to a different bug: say which difference you are chasing.
- Every difference is an implementation bug, a specification error, a specification gap or a quirk of the original. The first three are fixed; the last is decided, and the decision is written in a log whether you copy the quirk or not.
- Fuzz both programs. A crash in the original is not a behaviour to replicate.
- Test the tests with mutants. Survivors are either equivalent or holes, and only a look tells which.
- Keep a record that names the files by hash and says, in plain words, who did what and what was not covered.

## 30.19 What to carry forward

- Chapter 31 asks when any of this is allowed. The method here, observing behaviour, specifying it, implementing from the specification and recording all three, is the method; the law decides whether and when you may use it.
- The projects at the end of Part VII use this loop: the file-format and protocol projects end with an implementation tested against the original, and the clean-room project is this chapter plus Chapters 27 to 29 with provenance.
- The template appendices of this book (behavioural specification, provenance record, report) are the full-size versions of what this chapter's `records/` and `deviations.md` show in small.
