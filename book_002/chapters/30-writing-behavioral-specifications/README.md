# Chapter 30 — Writing Behavioral Specifications

<!-- diagrams: 5 -->

**Prerequisites:** Book 2, [Chapter 28](../28-clean-room-principles/README.md) and [Chapter 29](../29-designing-a-clean-room-workflow/README.md) (the principles and the workflow; this chapter writes the document that crosses the wall), [Chapter 24](../24-reverse-engineering-binary-file-formats/README.md) (ZPK) and [Chapter 25](../25-reverse-engineering-network-protocols/README.md) (KVP), whose format and protocol get the same treatment in §30.9. From Book 1: [Chapter 23 (Documentation)](../../../book_001/chapters/23-documentation/README.md) for writing things that others will use.

**By the end of this chapter you can:**
- Write a **behavioural specification**: scope, terms, numbered rules with a **status** and **evidence**, an error table, and a list of what is *not* specified.
- Derive **test cases from observations** and keep them in a form a program can run against the original, against a model, and (Chapter 31) against an independent implementation.
- Write the rules as an **executable model**, and use **random testing** to find the rules your hand-picked cases missed.
- Say, for every statement, whether it is **known** (observed or documented), **incidental**, **assumed** or **unspecified**.
- Apply the same method to a **file format** and a **network protocol**.

Chapter 29 ended at the airlock: a specification is the *only* thing the implementer gets. Whatever it leaves out, the implementer will guess; whatever it gets wrong, the implementation will faithfully reproduce. So the quality of the specification is the quality of the whole project, and it is the part of reverse engineering that most readers have never been taught: not *finding out*, but *writing down so that someone else can build from it*. The running subject is the one of Chapter 29: curl's `-r` option. Chapter 29's version 0 of the specification had five rules; this chapter produces version 1, with <!-- expect: python3 -I speccheck.py --coverage => R26 -->twenty-six numbered rows (two of them record what is *not* specified), and the most instructive part is **how version 0 turned out to be wrong**.

As before: no legal advice, and a clean-room method does not by itself make a project lawful (Chapter 32). This book does not show curl's source for this behaviour; everything here comes from running the tool and from its own `--help` text.

## 30.1 What a specification is for

```text
   observations ------> rules ------> test cases ------> model ------> implementation
   (transcripts,        (numbered,    (inputs and       (a second     (Chapter 31:
    --help text)         with status   expected result,  program:       built from the
                         and evidence) recorded)         the rules     spec, tested
                                                         as code)      against all of this)
        ^                                                     |
        +------- a mismatch sends you back to the observations ---+
```

It has four readers. The **implementer** has nothing else. The **reviewer** needs to check every rule against its evidence without the analyst in the room. The **tester** turns the rules into cases. And **you in six months** will have forgotten why rule 17 is there. Write for the second reader: *every rule must be checkable by someone who has never seen the program's code*.

A good specification:

- says **what**, never **how**. "VALUE is ARG unchanged unless R3 applies" is a rule; "the tool calls a number parser" is expression and stays in the analysis room (Chapter 28).
- gives each rule **one fact** and an **identifier**, so cases and reviews can point at it.
- carries each rule's **status** and **evidence** (§30.7).
- says what it does **not** cover, and keeps that list honest.
- is **versioned**, never edited in place (Chapter 29, exercise 3): a new version is a new file.

## 30.2 Anatomy: the specification of `-r`

The specification is `spec/curl-range-spec.md`. Its sections, in order: the subject and its pinned build; **terms** (ARG, VALUE, N, size); the **status** table; **Part A**, the request for `http://` URLs; **Part B**, the output for `file://` URLs; **Not specified**; and **how it was tested**. A rule is a table row:

```text
   | R3 | OBSERVED | If ARG begins with a number N (at most 9223372036854775807) that is not
   |    |          | followed by a minus sign, VALUE is N followed by `-`; ...           | C05 C06 C07 ... |
      ^      ^                              ^                                                  ^
      |      |                              |                                                  |
   identifier status                    the rule: one fact, observable                  the cases that test it
```

Here is the opening of Part A as it stands (R1 to R3; R4 onwards continue the table):

<!-- listing: spec/curl-range-spec.md:17-22 -->
```markdown
## Part A: the request, for `http://` URLs

| id | status | rule | cases |
|---|---|---|---|
| R1 | OBSERVED | With `-r ARG`, the request carries exactly one header line `Range: bytes=VALUE`, whatever the method (R8). | C01 C02 C03 C04 |
| R2 | OBSERVED | VALUE is ARG unchanged, unless R3 applies. Nothing is validated: `abc`, `9-0`, `1-2-3`, ` 5`, `+5`, `-` and `0-4, 6-8` are sent as typed (R4). | C01 C02 C03 C04 |
```

Read two rows of the table, R9 and R10 (further down), together. R9 is **required**: a user header replaces the generated one. R10 is the **incidental** fact about where the header sits in the request; an implementation that puts it elsewhere is not wrong, and the case that tests it is reported as a *note* and never fails a run. Separating the two is what keeps a specification from demanding more than the program promised.

## 30.3 Lab: from version 0 to version 1

Chapter 29's specification said, for R3: *if ARG consists only of decimal digits, VALUE is ARG followed by a minus sign.* It matched all nine transcripts of that chapter. It is also wrong, and `naive_vs_real.py` shows how: it applies the draft's rule and the tool's behaviour to ten arguments chosen to stress it.

<!-- run: python3 -I naive_vs_real.py -->
```text
$ python3 -I naive_vs_real.py
ARG                    draft v0 says            the tool sends
5                      5-                       5-                       ok
0                      0-                       0-                       ok
007                    007-                     7-                       DIFFERS
5abc                   5abc                     5-                       DIFFERS
12 34                  12 34                    12-                      DIFFERS
1.5-3                  1.5-3                    1-                       DIFFERS
5-                     5-                       5-                       ok
9223372036854775807    9223372036854775807-     9223372036854775807-     ok
9223372036854775808    9223372036854775808-     9223372036854775808      DIFFERS
abc                    abc                      abc                      ok
```

Five of ten differ. `007` becomes `7-`: the tool *parses* a number and prints it back, so leading zeros vanish. `5abc`, `12 34` and `1.5-3` become `5-`, `12-` and `1-`: once there is a number at the start that is not followed by a minus sign, **the rest of the argument is dropped**. And `9223372036854775808` (one more than the largest signed 64-bit number) is sent as typed: the number parser gave up. None of these is visible in a handful of transcripts of well-formed ranges, which is why the draft passed its review. **Chapter 29's reviewer signed a wrong rule, honestly.** The review checked the rules against the transcripts, and the transcripts were not adversarial. What found the errors is the next two sections: random testing (§30.8) and a habit of asking, for each rule, "what is the *nearest* input that would break it?"

Version 1 states R3 as "a number N, not followed by a minus sign, at most 2^63 - 1", marks "the rest is dropped" as **incidental** (R21; nobody should rely on it), and gives the overflow its own rule (R22). The nearest-input habit is the transferable part: for every rule, try the input one step past it (the next integer, the empty string, a leading space, a plus sign, a number with a decimal point).

## 30.4 Inputs and outputs

Part A is a *request* specification: what the tool sends. The observable is the header the server receives, so the test server of Chapter 29 is used again (`speccheck.py` has a recorder in it, on a free port of 127.0.0.1, which answers `200` with no body). Part B is an *output* specification: what the tool writes, for a `file://` URL, where no server is involved at all and the file is the input. A specification names, for each rule, **which observable** it is about: here the header line, standard output, standard error and the exit status.

The cases of Part B use a file of 20 bytes, `0123456789abcdefghij`: each byte shows its own position, so a result like `'cdefghij'` tells you at a glance that it starts at 12.

## 30.5 Edge cases: where the numbers are

Edge cases are where specifications earn their keep, and they are found by **choosing inputs at the boundaries**. The boundary of a range on a file of size 20 sits around 19, 20 and 21, and the tool is not symmetric about it. `edges.py` asks the real tool:

<!-- run: python3 -I edges.py -->
```text
$ python3 -I edges.py
A-B:
  -r 0-0    '0'                      status 0
  -r 0-19   '0123456789abcdefghij'   status 0
  -r 0-20   '0123456789abcdefghij'   status 0
  -r 19-19  'j'                      status 0
  -r 19-25  'j'                      status 0
  -r 20-20  ''                       status 0
  -r 21-30  ''                       status 36
A-:
  -r 19-    'j'                      status 0
  -r 20-    ''                       status 0
  -r 21-    ''                       status 36
-S:
  -r -1     'j'                      status 0
  -r -20    '0123456789abcdefghij'   status 0
  -r -21    '0123456789abcdefghij'   status 0
  -r -22    ''                       status 36
bad:
  -r 5-3    ''                       status 33
  -r -0     ''                       status 33
  -r abc    ''                       status 33
  -r +3-5   ''                       status 33
```

Read the three groups against R12 to R15. **`A-B`**: the end is *cut* to the file (`0-20` and `19-25` are not errors), a start equal to the size is an empty success (`20-20`), and a start past it is exit status 36. **`A-`**: the same on the start. **`-S`**: the last S bytes, with a surprise: `-21` (one more than the size) is the whole file, and only `-22` fails. A programmer who *guesses* the rule (a suffix longer than the file is an error) gets it wrong by exactly one, and the guess survives every test except the one at the boundary. Hence the cases C42, C43 and C44 at 20, 21 and 22.

```text
   file of 20 bytes:  indexes 0 ................................................ 19
   +------------------------------------------------------------------------------+
   -r A-    (start)   A = 0..19   bytes from A     A = 20   empty, status 0     A = 21+   status 36
   -r -S    (suffix)  S = 1..20   last S bytes     S = 21   the WHOLE file      S = 22+   status 36
                                  ^                           ^                           ^
                                  normal                  one past: lenient             error
```

## 30.6 Error behaviour

Errors are behaviour. An implementation that fails in a different way than the original (a different status, a different message) is incompatible for every script that tests the status. The tool has four distinct ways of failing on this option, all in the specification:

| situation | status | standard error |
|---|---|---|
| empty ARG (R5) | 2 | `curl: option -r: blank argument where content is expected` (`--range` when that is how it was typed) and the line `curl: try 'curl --help' for more information` |
| malformed range on `file://` (R15) | 33 | `curl: (33) Requested range was not delivered by the server` |
| start beyond the end (R12, R13) | 36 | `curl: (36) failed to resume file:// transfer` |
| suffix beyond the end plus one (R14) | 36 | `curl: (36) Could not resume download` |

Notice that two different messages share status 36: a specification that says only "status 36" lets the implementer pick one message and be wrong half the time. And notice what is *not* here: an HTTP request with a malformed `-r` is **not** an error at all (R4): the tool sends whatever it is given and lets the server decide. "No validation" is a rule too, and it is the one an implementer who has used other tools is most likely to "fix".

## 30.7 Known, incidental, assumed, unspecified

Every statement has a **status**, and a specification that does not say is lying by omission:

```text
   OBSERVED    seen in cases ---------------> an implementation MUST reproduce it
   DOCUMENTED  stated in --help or an RFC --> (same; cite the document)
   INCIDENTAL  seen, but not a promise -----> tested, reported as a note, never fails a run
   ASSUMED     believed, never tested ------> NOTHING may rely on it; it is a question for the analyst
   UNSPECIFIED exists, not defined ---------> the implementer may do anything; the tests skip it
```

R11 is **ASSUMED**: the specification says the header name in `-H` is probably matched without regard to case, because every HTTP implementation does, and has no case for it. `speccheck.py --coverage` lists every rule with the number of cases that test it, and an assumption shows up as a rule with **zero** cases:

<!-- run: python3 -I speccheck.py --coverage -->
```text
$ python3 -I speccheck.py --coverage
R1   OBSERVED      4 case(s) C01 C02 C03 C04
R2   OBSERVED      4 case(s) C01 C02 C03 C04
R3   OBSERVED      6 case(s) C05 C06 C07 C26 C40 C56
R4   OBSERVED      8 case(s) C08 C09 C10 C11 C12 C28 ...
R5   OBSERVED      4 case(s) C13 C14 C64 C55
R6   OBSERVED      3 case(s) C14 C15 C53
R7   OBSERVED      2 case(s) C16 C64
R8   OBSERVED      2 case(s) C17 C18
R9   OBSERVED      3 case(s) C19 C20 C21
R10  INCIDENTAL    2 case(s) C22 C23
R11  ASSUMED       0 case(s)
R21  INCIDENTAL    5 case(s) C24 C25 C58 C59 C57
R22  OBSERVED      2 case(s) C26 C27
R24  OBSERVED      1 case(s) C62
R12  OBSERVED      7 case(s) C30 C31 C32 C33 C34 C35 ...
R13  OBSERVED      4 case(s) C37 C38 C39 C40
R14  OBSERVED      4 case(s) C41 C42 C43 C44
R15  OBSERVED      4 case(s) C45 C46 C47 C48
R16  OBSERVED      1 case(s) C49
R17  INCIDENTAL    2 case(s) C50 C51
R19  OBSERVED      1 case(s) C52
R20  OBSERVED      1 case(s) C54
R23  OBSERVED      1 case(s) C61
R25  OBSERVED      1 case(s) C63
R18  UNSPECIFIED   0 case(s)
R26  UNSPECIFIED   0 case(s)
```

`R11` and the two `UNSPECIFIED` rows have no cases, and that is correct; an `OBSERVED` rule with no case would be a bug in the specification. (The check script of this chapter enforces both directions: every `OBSERVED` rule has a case, and the cases column of every rule is exactly the set of cases that cite it.)

## 30.8 Test cases from observations, a model, and random testing

A **test case** is an input and an expected result. These are recorded, not invented: `mkcases.py` reads `cases/cases.in` (a line per case: identifier, the rules it tests, `http` or `file`, the file's size, and the arguments) and **runs the real tool** to fill in `expect`. Two lines of the result:

<!-- listing: cases/curl-range.jsonl:1-2 -->
```text
{"id": "C01", "rules": ["R1", "R2"], "kind": "http", "size": 20, "args": ["-r", "0-9"], "expect": {"range_headers": ["Range: bytes=0-9"], "range_position": "after-host", "status": 0, "stderr": []}}
{"id": "C02", "rules": ["R1", "R2"], "kind": "http", "size": 20, "args": ["-r", "5-"], "expect": {"range_headers": ["Range: bytes=5-"], "range_position": "after-host", "status": 0, "stderr": []}}
```

Recording does not replace reading. The analyst *reviews* each recorded line (does the observed value agree with the rule that cites it?), and the committed file is checked against a fresh recording (`python3 mkcases.py --check`) so that a change in the tool or its build cannot go unnoticed. A case is run as `CMD -s -S ARGS... URL`, which any program with the same command line can answer: the real tool now, the independent implementation of Chapter 31 next.

<!-- run: python3 -I speccheck.py -->
```text
$ python3 -I speccheck.py
program: 64 of 64 cases pass
```

The **model**, `range_model.py`, is the specification as a *program*: `predict(args, kind, size)` returns what the rules say should happen. It is deliberately a second implementation, written from the rule table: if the rules are right, the model agrees with every case, and **if it does not, either the rules or the cases are wrong**:

<!-- run: python3 -I speccheck.py --model -->
```text
$ python3 -I speccheck.py --model
model: 64 of 64 cases pass
```

That is the same 64 cases checked against the *rules*; the next step checks the rules against the *program* on inputs nobody chose. `--random N` generates N random command lines inside the specified domain (numbers around the size of the file, the four forms of a range, comma lists, bad text, repeated options, `-H`), runs the real tool and the model on each, and reports every disagreement:

<!-- run: python3 -I speccheck.py --random 600 -->
```text
$ python3 -I speccheck.py --random 600
random: 600 command lines compared, 0 mismatches (0 skipped as unspecified), seed 1
```

**This is how version 0 became version 1.** The first model was the draft rules; the first random run found a handful of mismatches of two kinds, `1.5-3` (the "rest is dropped" behaviour) and a lone `-` on a file (the whole file, not an error, which is rule R23). Each mismatch is an *observation the hand-picked cases missed*; the cure is to look at the example, decide whether it is a new rule or an incidental one, and add the case (C58, C59, C60 and C61 were added that way). A fifth gap came later, from the challenge of §30.12: C64, `--range ''`, shows that the error message names the option **as typed** (`--range`), where the first draft of R5 had only ever been tried with `-r`. Random testing finds nothing about inputs outside its domain (the generator knows only the forms it was told), so the domain is part of the specification: R18 says what it skips.

```text
          +--------> random command line (seeded) --------+
          |                                               v
     a rule is wrong?  <---- compare ---- real tool       model (the rules)
          ^                                               |
          +---- new case, new or changed rule <--- a mismatch is an observation you did not have
```

## 30.9 The same method for a format and a protocol

A **file format** specification is a field table (Chapter 24's table for ZPK) plus cases: a *case* is an input set and the exact bytes (here, their sha256) the writer produces. `zpkcases.py record` runs the real writer on eight scenarios and writes `cases/zpk.jsonl`; `check CMD` runs any writer against it. Three programs pass: the real one, Chapter 28's clean C implementation (written from the table alone), and Chapter 28's Python candidate:

<!-- run: python3 -I zpkcases.py check -->
```text
$ python3 -I zpkcases.py check
zpk: 8 of 8 cases pass
```

<!-- run: mkdir -p out && gcc -O1 -w -o out/zclean ../28-clean-room-principles/candidates/clean/zpkw_clean.c && python3 -I zpkcases.py check out/zclean -->
```text
$ mkdir -p out && gcc -O1 -w -o out/zclean ../28-clean-room-principles/candidates/clean/zpkw_clean.c && python3 -I zpkcases.py check out/zclean
zpk: 8 of 8 cases pass
```

<!-- run: python3 -I zpkcases.py check "python3 -I ../28-clean-room-principles/challenge/cand-c.py" -->
```text
$ python3 -I zpkcases.py check "python3 -I ../28-clean-room-principles/challenge/cand-c.py"
zpk: 8 of 8 cases pass
```

Eight cases are a floor, not a proof, and the Python candidate disagrees with the C one on `ZPK_MTIME` values nobody put in the table (Chapter 28, exercise 4): *the cases are as good as the observations behind them*. What the cases do give you is a precise answer to "is this writer compatible on these inputs?", in a form that a build can run.

A **protocol** specification adds *order*: a rule says "after X, the server answers Y", and a case is a **conversation**. The KVP server of Chapter 25 serves one session and exits, so each case starts one. The cases in `cases/kvp.jsonl` give a flavour of the rules:

| rule | statement (from Chapter 25's observations) | case |
|---|---|---|
| K1 | `HELLO` is answered by `WELCOME` carrying a session number (opaque: the cases do not fix it) and the maximum value length, 64 | K2, K3 |
| K2 | any request before `HELLO` is answered by `ERROR` 4, `hello first` | K1 |
| K3 | `SET`, `GET`, `DEL`: `OK`; `VALUE`; `NOTFOUND` for a missing key; deleting twice gives `NOTFOUND` the second time | K4 |
| K4, K8 | a value of 64 bytes is stored, 65 is `ERROR` 3; the ninth key is `ERROR` 7, `store full` | K5, K10 |
| K5, K6, K7, K9 | bad magic or version: `ERROR` 5; a wrong checksum: `ERROR` 1; a key length that overruns the payload: `ERROR` 6; an unknown type: `ERROR` 2 | K6 to K9, K11 |
| K10 | every reply carries the request's sequence number | all |

Two servers answer the same cases: the C server of Chapter 25 and the Python server written from the specification alone.

<!-- run: python3 -I kvpcases.py -->
```text
$ python3 -I kvpcases.py
kvp: 12 of 12 cases pass
```

<!-- run: python3 -I kvpcases.py --server "python3 ../25-reverse-engineering-network-protocols/kvpserver.py" -->
```text
$ python3 -I kvpcases.py --server "python3 ../25-reverse-engineering-network-protocols/kvpserver.py"
kvp: 12 of 12 cases pass
```

A protocol specification also says what is **opaque**: the session number in `WELCOME` is a wildcard in the cases (`????????0040`), because the one value observed, `0x00001000`, is the same every time and that is surely an accident of the implementation, not a promise.

## 30.10 Habits of a good specification

- **Say what, not how**, and watch for words from the program ("calls", "function", "buffer", "structure", "flag").
- **One fact per rule; an example per rule.** A rule without an example cannot be checked.
- **Name the observable.** Header? Standard output? Exit status? Bytes of a file?
- **Put the odd cases in the table**, with their status. An undocumented quirk reproduced by accident is the sign of contamination (Chapter 28); a documented one reproduced on purpose is a decision.
- **Keep unknowns visible.** `ASSUMED` and `UNSPECIFIED` are information, not failures.
- **Version it.** `range-spec-v0.md` is not edited into version 1; version 1 is a new file with a changelog that says what version 0 got wrong.
- **Test the spec as you would test code**: against the original, against a model, and with random inputs.

## 30.11 Guided exercises

Each has a solution in `book_002/exercises/solutions/ch30/` and is re-derived by `check_ch30.py`.

1. **A rule and a case.** `-r 1-2 --range 4-6`: which wins, the later or the one given with the long name? Observe, add a **rule** to the specification (a new id) and a **case** to `cases/cases.in`, re-record, and show the model, the program and the coverage report agree.
2. **Break the spec, and watch it break.** In a copy of `range_model.py`, change R14 so that a suffix of size plus one is an *error*. Which cases fail under `speccheck.py --model`? Does `--random` find it too, and with how few lines?
3. **Name the status.** For each statement, say OBSERVED, DOCUMENTED, INCIDENTAL, ASSUMED or UNSPECIFIED, and why: (a) the `Range:` line comes right after `Host:`; (b) `-r 0-9` sends `bytes=0-9`; (c) a user header named `range:` in lower case replaces the generated one; (d) `file://` ranges with 25-digit numbers give status 33; (e) `-r 5abc` sends `bytes=5-`; (f) the help text lists `-r, --range <range>`.
4. **Another writer.** Write three new ZPK cases (add them to `SCENARIOS` of `zpkcases.py`: for example a name with a path, an archive of two empty files, `ZPK_MTIME=0`), re-record, and run the real writer, the C candidate and the Python candidate. Do the three agree? If not, what does the disagreement tell you about the *specification*, and what should it say?
5. **A protocol case.** Add two cases to `cases/kvp.jsonl`: one for `LIST` with two keys, and one for a sequence number that wraps (a request with sequence 255 followed by 0). Run both servers. If they differ, that is a finding: which one should the specification follow?

## 30.12 Independent challenge: `-C` on a file

`curl -C N URL` is "continue at offset N". On a `file://` URL it behaves a lot like `-r N-`, and it has rules of its own (and some error messages of its own). Specify **`-C N` for `file://` URLs**:

1. Observe: for a 20-byte file, what do `-C 0`, `5`, `19`, `20`, `21`, `007`, a negative number, a non-number and a range such as `5-9` do (standard output, status, standard error)? What if `-C` is given twice, and what if `-C` and `-r` are given together?
2. Write a specification in the style of this chapter (terms, status, rules with ids, error table, not-specified) as a Markdown file.
3. Write cases (at least twelve), a model, and run `random` comparison between the model and the real tool for at least 300 command lines. Report mismatches and what you did about them.
4. List the differences between `-C N` and `-r N-` that an implementer who knew only `-r` would get wrong.

Compare with `exercises/solutions/ch30/challenge-spec.md`.

## 30.13 Documentation exercise

The tool's own `--help` is documentation, and so are RFCs. Using them as *evidence*:

1. Find, in `curl --help all`, the exact line for `-r` and the line for `-C`, and say what each promises and what it leaves out.
2. RFC 9110 (HTTP Semantics), section 14.1.2 (I cite it from memory of the RFC's layout; fetch the RFC and check the number), defines the three forms of a byte range (`first-last`, `first-`, `-suffix`). Read it, and compare with R2: which of the strings that `-r` sends unchanged are **not** valid byte-range specifications by that RFC (give three from the cases), and what does a *server* do with them?
3. Check, with the recording server, that the generated header uses the unit name `bytes` and a single `=`, as the RFC's grammar requires.

## 30.14 Summary

- A **behavioural specification** is the document that crosses the wall: scope, terms, **numbered rules with status and evidence**, error table, and an honest list of what is **not** specified.
- **Test cases are recorded from the real program** and reviewed; they are run against the original, a **model** written from the rules, and (Chapter 31) the independent implementation.
- **Version 0 was wrong** and a reviewer signed it: random testing and the habit of trying the *nearest* input to each rule found the errors.
- **Edge cases** live at boundaries (here 19, 20, 21 and 22 on a 20-byte file); **error behaviour** (status, message) is behaviour; **no validation** is a rule.
- Every statement is **observed, documented, incidental, assumed or unspecified**, and a case never tests an assumption.
- The same method specifies a **file format** (golden archives, sha256) and a **protocol** (conversations; opaque fields are wildcards).

**Carry forward.** Chapter 31 builds an independent implementation from `spec/curl-range-spec.md` and `cases/`: a program with the same command line as the tool for these options, tested with `speccheck.py --impl`, with differential and fuzz testing against the real thing, and a record of every deviation. Chapter 32 is about the boundaries of all this: legal, ethical and professional.
