# Chapter 30 — Documentation and Maintenance

<!-- diagrams: 5 -->

Code is read many more times than it is written, and software that people depend on lives for years after its author has moved on. The two things that decide whether such software
stays usable are the ones this chapter is about: what is *written down* about it, and what is *promised* about its future. Both rot, quietly, unless something checks them. So this chapter treats documentation
the way the rest of the book treats code: as something with tests.

The running example is **tally**, a small library and command line tool that counts lines, words and bytes (`wc` with a library). The counting is deliberately boring; the point is everything around it: doc comments, a user guide, man
pages, a configuration reference, decision records, a changelog, a compatibility policy, a C interface, a release procedure and a script that runs all the checks. Every claim in those documents that can be checked by a program
*is* checked by one.

**Prerequisites.** Chapter 3 (the build system, `zig build docs`, `export fn` and the C ABI) and Chapter 4 (the workshop); from Book 2, [Chapter 17](../../../book_002/chapters/17-linking-and-runtime-resolution/README.md) (symbols and shared libraries). No other Book 3
chapter is required; the example project is self-contained.

**By the end of this chapter you can:**

- write doc comments that say what a function *promises* and measure how many public declarations lack one;
- keep the examples in the documentation compiling, with a test;
- write a man page for a command and its configuration file and check that it agrees with the program;
- record an architecture decision so that a later maintainer can understand and revisit it;
- state a compatibility policy and check a change against it, for the Zig API **and** for the C interface;
- put all of that in a script that a developer and a CI service run identically;
- release a new version without forgetting a place where the version number lives.

## 30.1 What documentation is for

Documents answer different questions, and one document that tries to answer all of them answers none well. A useful split, for software like this:

```text
  Question the reader has               Document               Where it lives
  ------------------------------------  ---------------------  ---------------------------------
  "how do I use this function?"         API reference          doc comments in the source (///)
  "how do I do the common things?"      user guide, examples   docs/user-guide.md, man pages
  "what exactly can I put in the file?" reference               docs/config.md, tally.conf(5)
  "why is it built this way?"           explanation            docs/architecture.md, docs/adr/
  "what will change under me?"          policy                 docs/compat.md, CHANGELOG.md
```

The reference answers should sit *next to the code they describe* (doc comments), because that is the only place that is updated at the moment the code changes. The other documents are
cheaper to write and more likely to be wrong, which is why they get the tests.

## 30.2 The example project

```text
$ ls src docs docs/adr man tools ci
ci:
ci.sh
ci.yml

docs:
adr
architecture.md
compat.md
config.md
index.md
maintenance.md
user-guide.md

docs/adr:
0001-one-library-two-front-ends.md
0002-no-allocator-no-io-in-the-library.md
0003-frozen-c-structures.md
README.md

man:
tally.1
tally.conf.5

src:
capi.zig
main.zig
tally.zig

tools:
adrcheck.py
apidiff.py
doccov.py
examples.py
linkcheck.py
synccheck.py
```

`src/tally.zig` is the library (no allocator, no I/O: see [ADR 0002](docs/adr/0002-no-allocator-no-io-in-the-library.md)), `src/main.zig` the tool and `src/capi.zig` the C interface that becomes
`libtally.so`. `zig build` builds all three; `zig build test` runs the library's tests.

<!-- run: zig build 2>&1 | head -3; ./zig-out/bin/tally --version; printf 'one two\nthree\n' | ./zig-out/bin/tally -->
```text
$ zig build 2>&1 | head -3; ./zig-out/bin/tally --version; printf 'one two\nthree\n' | ./zig-out/bin/tally
tally 1.1.0
       2       3      14
```

The shared library exports exactly three symbols (the extra weak symbols in a Debug build are the sanitizer runtime and are not part of the interface):

<!-- run: nm -D --defined-only zig-out/lib/libtally.so | grep ' T ' | awk '{print $3}' -->
```text
$ nm -D --defined-only zig-out/lib/libtally.so | grep ' T ' | awk '{print $3}'
tally_count
tally_count_ex
tally_version
```

## 30.3 API documentation: doc comments

Zig has two kinds of documentation comment. `//!` at the top of a file documents the *file* (the module); `///` directly above a declaration documents *that declaration*. They are plain text with Markdown;
`zig build docs` turns them into a browsable reference. What belongs in one? Not a restatement of the name, but the things a caller cannot see: what the function **promises** (including the edge cases), what it
**requires** from the caller, what it **returns when it fails**, and since when. Compare the two comments below; the first tells you nothing the signature does not.

```text
  /// Counts the data.                                            <- says nothing the name does not
  /// Count `data`. ... A final line with no newline is not       <- says what the result means
  /// counted, as in `wc -l`.
```

<!-- listing: src/tally.zig:32-49 -->
```zig
pub fn count(data: []const u8) Counts {
    var c: Counts = .{};
    var in_word = false;
    var line: u64 = 0;
    for (data) |b| {
        c.bytes += 1;
        if (b == '\n') {
            c.lines += 1;
            c.max_line = @max(c.max_line, line);
            line = 0;
        } else line += 1;
        const space = isSpace(b);
        if (!space and !in_word) c.words += 1;
        in_word = !space;
    }
    c.max_line = @max(c.max_line, line);
    return c;
}
```

The comment states the result for a case that the code does not make obvious (a cut inside a word) and points to the type that handles it. Zig has no private fields, so a struct's internal state is public; the right
thing is to *document it as internal* instead of leaving it silent:

<!-- listing: src/tally.zig:66-73 -->
```zig
/// Counts a stream delivered in pieces of any size. Feed the pieces in order with `feed`, then read `total`.
pub const Counter = struct {
    /// The counts so far. `max_line` is final only after `finish`.
    total: Counts = .{},
    /// Internal state (Zig has no private fields): whether the last byte fed was part of a word. Do not touch.
    in_word: bool = false,
    /// Internal state: bytes of the current line so far. Do not touch.
    line: u64 = 0,
```

**Generated documentation.** `zig build docs` builds the reference into `zig-out/docs`:

<!-- run: zig build docs 2>&1 | head -2; ls zig-out/docs -->
```text
$ zig build docs 2>&1 | head -2; ls zig-out/docs
index.html
main.js
main.wasm
sources.tar
```

`index.html`, `main.js` and `main.wasm` are the viewer; the pages are produced in the browser from `sources.tar`, which holds the source files. That has a testable consequence: the documentation always contains the
current doc comments, and a script can check that a file is in it:

<!-- run: tar tf zig-out/docs/sources.tar | grep '^tally/' -->
```text
$ tar tf zig-out/docs/sources.tar | grep '^tally/'
tally/tally.zig
tally/capi.zig
tally/main.zig
```

**How much is documented? Count.** `tools/doccov.py` reads Zig source and reports which `pub` declarations and public struct fields have no `///` comment. It is a few dozen lines, reads lines rather than syntax (its
limits are written in `docs/maintenance.md`) and it gives a number a build can fail on:

<!-- run: python3 -I tools/doccov.py src/tally.zig src/capi.zig -->
```text
$ python3 -I tools/doccov.py src/tally.zig src/capi.zig
src/tally.zig: 22 items, 22 documented (100%)
src/capi.zig: 12 items, 12 documented (100%)
```

To see it fail, run it on the 1.0.0 snapshot in `versions/`, in which one function was left without a comment (exercise 1):

<!-- run: python3 -I tools/doccov.py versions/v1.0.0/tally.zig; echo "exit status $?" -->
```text
$ python3 -I tools/doccov.py versions/v1.0.0/tally.zig; echo "exit status $?"
versions/v1.0.0/tally.zig: 9 items, 8 documented (89%)
  missing: versions/v1.0.0/tally.zig:46 total_of
exit status 1
```

## 30.4 Examples that cannot rot

Prose examples go stale first: a function is renamed, the guide still shows the old name, and the reader's first experience is a compile error. The cure is to make the examples *tests*.
`docs/user-guide.md` marks each example `<!-- example: NAME -->`; `tools/examples.py` extracts the Zig blocks, writes each to a file that imports the library as `tally`, and runs it with `zig test`:

<!-- listing: docs/user-guide.md:20-25 -->
```markdown
test "count a small text" {
    const c = tally.count("one two\nthree\n");
    try std.testing.expectEqual(@as(u64, 2), c.lines);
    try std.testing.expectEqual(@as(u64, 3), c.words);
    try std.testing.expectEqual(@as(u64, 14), c.bytes);
}
```

<!-- run: python3 -I tools/examples.py docs/user-guide.md -->
```text
$ python3 -I tools/examples.py docs/user-guide.md
docs/user-guide.md: example count_basic ok
docs/user-guide.md: example counter_pieces ok
docs/user-guide.md: example totals ok
examples: 3 compiled and run, 0 failed
```

An example is a `test` block, so it states what it expects and fails when the library disagrees. The checker must also be able to fail: with an example that calls a function that does not exist, it reports `FAILED` and
exits with status 1 (exercise 5 does this in a private copy).

## 30.5 Man pages

A command that people run should have a manual page: it is where the user already is when they have a question, `man` finds it without a network, and the format has had fifty years to settle. A man page is a text file in the
**roff** language; the macros of the `man` package are few: `.TH` (title, section, date, version), `.SH` (a section), `.TP` (a "tagged paragraph": a term and its description), `.B` and `.I` (bold, italic), `.PP`, `.nf`/`.fi`
(no fill: for examples). Here is the first part of `man/tally.1`:

<!-- listing: man/tally.1:1-24 -->
```text
.TH TALLY 1 "2026-11-17" "tally 1.1.0" "User Commands"
.SH NAME
tally \- count lines, words and bytes
.SH SYNOPSIS
.B tally
[\fB\-l\fR] [\fB\-w\fR] [\fB\-c\fR] [\fB\-\-config\fR \fIFILE\fR] [\fIFILE\fR...]
.br
.B tally
\fB\-\-version\fR | \fB\-\-help\fR
.SH DESCRIPTION
.B tally
prints the number of lines, words and bytes of each
.IR FILE .
With no
.I FILE
it reads standard input.
When there is more than one
.I FILE
it also prints a line named
.B total
that adds them up.
.PP
A line is counted by its newline byte, so a last line without one is not counted
(the same rule as
```

Sections come in a **conventional order**, and `man 7 man-pages` lists it: NAME, SYNOPSIS, DESCRIPTION, OPTIONS, EXIT STATUS, FILES, EXAMPLES, SEE ALSO, among others (the documentation exercise
checks tally.1 against that list). You can render a page without installing it with `man -l`:

<!-- run: MANWIDTH=72 man -l man/tally.1 2>/dev/null | col -bx | sed -n 1,14p -->
```text
$ MANWIDTH=72 man -l man/tally.1 2>/dev/null | col -bx | sed -n 1,14p
TALLY(1)                     User Commands                     TALLY(1)

NAME
       tally - count lines, words and bytes

SYNOPSIS
       tally [-l] [-w] [-c] [--config FILE] [FILE...]
       tally --version | --help

DESCRIPTION
       tally  prints the number of lines, words and bytes of each FILE.
       With no FILE it reads standard input.  When there is  more  than
       one FILE it also prints a line named total that adds them up.
```

and `groff` is a linter for the source: `-ww` turns all warnings on and `-z` suppresses the output, so any message is a mistake in the page:

<!-- run: groff -man -ww -z man/tally.1 man/tally.conf.5 && echo "no warnings" -->
```text
$ groff -man -ww -z man/tally.1 man/tally.conf.5 && echo "no warnings"
no warnings
```

(`mandoc -Tlint` is a stricter linter; it was not installed here, so this chapter does not use it.)

## 30.6 Documentation that must agree with the code

A man page and a configuration reference repeat facts the program already knows: the options, the keys, the exit statuses, the version. Repeated facts drift. `tools/synccheck.py` compares them with the program itself:
the version in the library, in `tally --version`, in the footer of both man pages and in the changelog; the options in `tally --help` against the man page; the configuration keys the parser accepts (found in the source) against
`tally.conf(5)` and `docs/config.md`; the exit statuses in `main.zig` against the man page; and the lint above.

<!-- run: python3 -I tools/synccheck.py -->
```text
$ python3 -I tools/synccheck.py
ok    version: library, tool, man pages and changelog agree
ok    command line: --help and the man page list the same options
ok    configuration: keys ['max_line_warn', 'mode'] and values ['all', 'bytes', 'lines', 'words'] are in tally.conf(5) and config.md
ok    exit statuses ['0', '1', '2'] are the documented ones
ok    man pages: groff -ww reports no warning
```

A checker earns trust by failing. `sync_demo.sh` makes a private copy and introduces one kind of drift into it. The man page of the configuration file renames a key:

<!-- run: ./sync_demo.sh key -->
```text
$ ./sync_demo.sh key
FAIL  configuration: keys ['max_line_warn', 'mode'] and values ['all', 'bytes', 'lines', 'words'] are in tally.conf(5) and config.md: missing: ['max_line_warn']
```

The manual page claims the tool exits with 3 where the code says 2:

<!-- run: ./sync_demo.sh exit -->
```text
$ ./sync_demo.sh exit
FAIL  exit statuses ['0', '1', '2'] are the documented ones: code ['0', '1', '2'], man page ['0', '1', '3']
```

The man pages say 1.1.1 when everything else says 1.1.0:

<!-- run: ./sync_demo.sh version -->
```text
$ ./sync_demo.sh version
FAIL  version: library, tool, man pages and changelog agree: library 1.1.0, tool 'tally 1.1.0', changelog 1.1.0, man pages ['1.1.1', '1.1.1']
```

(The first version of `synccheck.py` did *not* catch a man page that documented an option the tool does not have: the control for exercise 3 found that gap and it was fixed. A checker that has never been seen to fail is
a belief, not a check.)

The same facts in the configuration reference appear in a table. A column that the program can *generate* would remove even this duplication; I did not do that here, because a generated table is one more thing to keep
working, and three agreeing places were enough for a project this size.

## 30.7 Architecture decisions

A year from now somebody will ask why the library does not allocate, or why the C structures never change, and the people who knew will have left. An **architecture decision record** (ADR) is a short file that keeps the
*reason*: the context that forced a choice, the decision, and what it costs. Records are numbered, dated and never edited once accepted; a changed mind is a new record that says it supersedes the old one, so the history stays readable.

<!-- listing: docs/adr/0003-frozen-c-structures.md -->
```markdown
# ADR 0003: Frozen C structures

Status: Accepted
Date: 2026-11-17

## Context

Version 1.1.0 wanted a new counter, `max_line`. C callers allocate `TallyCounts` themselves, so adding a field would make old binaries
write past their buffer. We checked (`abi_demo.sh wrong` in the repository): a C program compiled against the 1.0.0 header, run with the changed library, had the 8 bytes behind its structure overwritten.

## Decision

A published `extern struct` is never changed. New fields get a new structure (`TallyCountsEx`) and a new function (`tally_count_ex`);
the old function keeps filling the old structure.

## Consequences

* Old binaries keep working on every 1.x library.
* The C interface grows by pairs; in a major release the old pair may be removed after deprecation.
* The Zig `Counts` struct is not frozen (Zig callers recompile), so it gained `max_line` directly.
```

`tools/adrcheck.py` checks the form: the numbers have no gaps, each record has a title with its own number, a `Status:` and a `Date:`, the three sections, an entry in `docs/adr/README.md`, and a superseding record that exists.

<!-- run: python3 -I tools/adrcheck.py docs/adr -->
```text
$ python3 -I tools/adrcheck.py docs/adr
adrcheck: 3 records, 0 problems
```

Record the decisions that are expensive to reverse (a file format, a public interface, a dependency) and the ones that look wrong to a newcomer. Not every choice needs one, and a record nobody can find is worth nothing:
the index is part of the system.

## 30.8 Versioning and compatibility

A version number is a promise about *what may break*. **Semantic versioning** gives the three parts a meaning: a change that can break a caller needs a new MAJOR number, a backward-compatible addition a new MINOR, and a fix that changes
no promise a PATCH. The hard part is deciding what a "caller" depends on. For tally there are four interfaces (the Zig API, the C interface, the command line, the configuration file; `docs/compat.md`), and the C
interface is the unforgiving one.

**The C interface and structure layout.** A Zig caller recompiles against a new library. A C program does not: it was compiled against a header, allocated a `TallyCounts` of 24 bytes on its stack, and calls into whatever `libtally.so` it finds at run
time. Version 1.1.0 wanted a new counter, `max_line`. Adding it to the structure is the obvious change, and it is wrong. `abi_demo.sh` runs a C program written against the 1.0.0 layout (`c/old_caller.c`, with a "canary" value right behind its structure) against
two libraries. First the real 1.1.0, which kept the old structure and added a new one:

<!-- run: ./abi_demo.sh good -->
```text
$ ./abi_demo.sh good
lines 2 words 3 bytes 14
canary intact
```

and then a 1.1.0 in which the old structure itself grew a field:

<!-- run: ./abi_demo.sh wrong -->
```text
$ ./abi_demo.sh wrong
lines 2 words 3 bytes 14
canary overwritten
```

```text
  caller's stack frame (compiled against 1.0.0)          the library writes (tempting 1.1.0)
  +----------+----------+----------+----------+          +-------+-------+-------+----------+
  | lines 8B | words 8B | bytes 8B | canary 8B|          | lines | words | bytes | max_line | <- 32 bytes
  +----------+----------+----------+----------+          +-------+-------+-------+----------+
  \________ TallyCounts, 24 bytes _/                                                  ^
                                                          overwrites the canary (and in a real program something else)
```

Neither program has a compile error and both print the right counts; one of them corrupts memory. (The C program is the one place this chapter uses C: only a C compiler shows what a C caller assumes about a structure.)
The rule that follows is in the policy: a published structure that C code allocates is **frozen**; new fields get a new structure and a new function (`TallyCountsEx`, `tally_count_ex`).

**Checking a change.** A policy that is only written down is a hope. `tools/apidiff.py` compares two versions on the three views that can break a caller, and says which version bump the difference needs and whether the bump that was made is enough:
the signatures of the Zig `pub` declarations and the fields of the public structs, the field lists of the C structures, and the symbols `libtally.so` exports (built from `capi.zig` and read with `nm -D`).

<!-- run: python3 -I tools/apidiff.py versions/v1.0.0 src -->
```text
$ python3 -I tools/apidiff.py versions/v1.0.0 src
versions/v1.0.0 (1.0.0)  ->  src (1.1.0)
  added    zig const ConfigError
  added    zig const Mode
  added    zig field Config.max_line_warn
  added    zig field Config.mode
  added    zig field Counter.in_word
  added    zig field Counter.line
  added    zig field Counter.total
  added    zig field Counts.max_line
  added    zig fn Counter.feed
  added    zig fn Counter.finish
  added    zig fn parseConfig
  added    zig type Config
  added    zig type Counter
  added    c-struct TallyCountsEx
  added    symbol tally_count_ex
needed bump: minor; bump made: minor
verdict: ok
```

1.0.0 to 1.1.0 only *adds* things (a new function, new fields with defaults, a new structure and a new symbol), so a minor release is enough. Now a "patch release" built from 1.1.0 in which someone reordered the parameters of `add` and dropped `tally_count_ex`:

<!-- run: python3 -I tools/apidiff.py src versions/v1.1.1-bad; echo "exit status $?" -->
```text
$ python3 -I tools/apidiff.py src versions/v1.1.1-bad; echo "exit status $?"
src (1.1.0)  ->  versions/v1.1.1-bad (1.1.1)
  CHANGED  zig fn add: (total: *Counts, part: Counts) void  ->  (part: Counts, total: *Counts) void
  REMOVED  symbol tally_count_ex
needed bump: major; bump made: patch
verdict: VERSION TOO LOW: this change needs a major release
exit status 1
```

The tool refuses it: a changed signature breaks every Zig caller, a removed symbol breaks every C program that was linked against it, and a patch number promises neither. And the tempting 1.1.0 of the demonstration above:

<!-- run: mkdir -p out; python3 -I tools/apidiff.py versions/v1.0.0 versions/v1.1.0-wrong > out/wrong.txt; echo "exit status $?"; tail -3 out/wrong.txt -->
```text
$ mkdir -p out; python3 -I tools/apidiff.py versions/v1.0.0 versions/v1.1.0-wrong > out/wrong.txt; echo "exit status $?"; tail -3 out/wrong.txt
exit status 1
  CHANGED  c-struct TallyCounts: lines:u64,words:u64,bytes:u64  ->  lines:u64,words:u64,bytes:u64,max_line:u64
needed bump: major; bump made: minor
verdict: VERSION TOO LOW: this change needs a major release
```

No symbol was removed and the Zig API only grew, so a check of symbols alone would have passed it; the check of the C structures caught it. Each of the three views catches something the other two miss.

```text
                        Zig API       C structures      exported symbols
  1.0.0 -> 1.1.0        additions     a new struct      a new symbol            minor: ok
  1.1.0 -> 1.1.1-bad    add() changed unchanged         tally_count_ex gone     needs major
  1.0.0 -> 1.1.0-wrong  additions     TallyCounts grew  unchanged               needs major
```

**Deprecation.** A major release may remove what a minor release deprecated: the old way keeps working for at least one minor release and its doc comment starts `Deprecated since X.Y.0: use NAME.` (the policy has the exact rule). Zig itself
shows how: in Zig 0.17.1 `std.meta.fields` is kept as a `@compileError("deprecated in favor of @typeInfo")` that names its replacement (Chapter 3), so old code fails at compile time with a message that says what to do, not at run time with a surprise.

## 30.9 Testing and continuous integration

Everything above is a command. `ci/ci.sh` runs them all in the order a change must pass them:

<!-- listing: ci/ci.sh:6-22 -->
```bash
step() {                      # step NAME COMMAND...
  local name=$1; shift
  if out=$("$@" 2>&1); then echo "PASS $name"; else echo "FAIL $name"; echo "$out" | tail -8 | sed 's/^/     /'; fail=1; fi
}
step "formatting (zig fmt --check)"       zig build fmt
step "build"                              zig build
step "unit tests"                         zig build test
step "generated API docs"                 bash -c 'zig build docs && test -s zig-out/docs/index.html && tar tf zig-out/docs/sources.tar | grep -q "tally/tally.zig"'
step "doc comment coverage = 100%"        python3 -I tools/doccov.py src/tally.zig src/capi.zig
step "examples in the docs compile"       python3 -I tools/examples.py docs/user-guide.md
step "relative links"                     python3 -I tools/linkcheck.py README.md docs/*.md docs/adr/*.md CHANGELOG.md
step "docs agree with the code"           python3 -I tools/synccheck.py
step "decision records"                   python3 -I tools/adrcheck.py docs/adr
step "compatible with the last release"   python3 -I tools/apidiff.py versions/v1.0.0 src
step "cross-build aarch64-linux-musl"     zig build -Dtarget=aarch64-linux-musl --prefix out/cross/aarch64
step "cross-build x86_64-windows"         zig build -Dtarget=x86_64-windows --prefix out/cross/windows
exit $fail
```

<!-- run: ci/ci.sh -->
```text
$ ci/ci.sh
PASS formatting (zig fmt --check)
PASS build
PASS unit tests
PASS generated API docs
PASS doc comment coverage = 100%
PASS examples in the docs compile
PASS relative links
PASS docs agree with the code
PASS decision records
PASS compatible with the last release
PASS cross-build aarch64-linux-musl
PASS cross-build x86_64-windows
```

The same script is the one a developer runs before pushing and the one a CI service runs after: CI is *a script you can run*, not a place you push to. A service only adds a clean machine, the trigger and the history. `ci/ci.yml`
is a workflow for GitHub Actions that does exactly that: it installs `groff` and Zig, **checks the compiler's tarball against the checksum** published for 0.17.1 (the one Chapter 4 verified), and runs `ci/ci.sh`.

<!-- listing: ci/ci.yml:4-19 -->
```yaml
name: ci
on: [push, pull_request]
jobs:
  checks:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v4
      - name: install groff and Zig 0.17.1
        run: |
          sudo apt-get update && sudo apt-get install -y groff
          curl -fsSLO https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz
          echo "3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a  zig-x86_64-linux-0.17.1.tar.xz" | sha256sum -c -
          tar xf zig-x86_64-linux-0.17.1.tar.xz
          echo "$PWD/zig-x86_64-linux-0.17.1" >> "$GITHUB_PATH"
      - name: all checks
        run: book_003/chapters/30-documentation-and-maintenance/ci/ci.sh
```

I could not run that workflow (this book's machine has no GitHub), only check that it is valid YAML; the script it calls ran above. The cross-builds at the end of `ci.sh` build for `aarch64-linux-musl` and `x86_64-windows`
without running the result; that is a build check, not a test on those systems. (It found a real portability bug when first run: `std.process.Args.Iterator.init` is a compile error on Windows in Zig 0.17.1 and the tool had to use `iterateAllocator`.)

## 30.10 Maintaining long-lived software

Most of a program's life is maintenance, and a few habits decide whether it is bearable.

- **Pin the toolchain and say so.** The standard library of Zig changes between releases; this book is for 0.17.1. A project states the compiler version it builds with (`.minimum_zig_version` in a packaged project) and moving to a newer one is a planned change with its own commit, not an accident of whoever installed Zig last.
- **A changelog is for people, not for `git log`.** One entry per user-visible change, grouped (Added, Changed, Deprecated, Removed, Fixed), and the date and the version: the format of [Keep a Changelog](https://keepachangelog.com/) is a good default. A changelog that is written at release time from memory loses the entries for the things nobody remembers.
- **Release by checklist, and automate the checklist.** The release steps in `docs/maintenance.md` have a place for the version number in four files; `synccheck.py` is what catches the fifth, forgotten, one (exercise 6 forgets the man pages on purpose).
- **Keep the old behaviour testable.** The 1.0.0 snapshot in `versions/` is not clutter: it is what lets `apidiff.py` say that 1.1.0 is compatible with it. Keep a snapshot of every release that people may still be running.
- **Delete what nobody maintains.** A document that is wrong is worse than no document, and a check that nobody trusts gets disabled. If a check cannot be made reliable (it is flaky, or it needs the network), say so and move it out of the default run, as `check-links` is for the whole repository.

```text
                          code change
                               |
        +----------+-----------+-----------+-----------+
        v          v           v           v           v
    unit tests  doc comment  examples   man pages   apidiff vs the
    (zig build  coverage     compile    + config    last release
     test)      (doccov)     (examples) agree       (version bump?)
                               \          |          /
                                +---- ci/ci.sh ----+  ->  merge
```

## Guided exercises

Each has a solution in [`exercises/solutions/ch30/`](../../exercises/solutions/ch30/) and is re-run by `check_ch30.py`.

1. **Cover it.** Run `tools/doccov.py` on `versions/v1.0.0/tally.zig`. Which declaration is undocumented? Write its comment from what the function *does*, put it in a copy, and show the coverage reach 100%.
2. **Read `apidiff`.** Run it on `src` against `versions/v1.1.1-bad`, and on `versions/v1.0.0` against `versions/v1.1.0-wrong`. For each finding, say which callers break and why the version made was too low.
3. **Make the checker fail.** In a private copy of `man/`, rename a configuration key in `tally.conf.5`, document an option the tool does not have, and change an exit status. Show `synccheck.py` reject each.
4. **Record a decision.** Write ADR 0004, "Unknown configuration keys are errors", with its context, decision and consequences. Add it to the index and make `adrcheck.py` pass; then delete ADR 0002 from a copy and see what the check says.
5. **An example that rots.** Add a block to a copy of the user guide that calls a function the library does not have. Show `examples.py` fail, then correct it.
6. **A patch release by hand.** In a private copy, make release 1.1.1: a changelog entry, the version in the library and in both man pages. Rebuild, run `synccheck.py` and `apidiff.py` against the original. Then repeat, forgetting the man pages, and see which check notices.

## Independent challenge: document it

`challenge/ringbuf.zig` is a fixed-capacity ring buffer of `u32` with no documentation at all (`tools/doccov.py` gives it 0%). Write: a `//!` module comment and a `///` comment for every public declaration and field (100% coverage) that says what
each promises, including what happens when the ring is full, empty, or created with no storage; a short guide with two examples that `examples.py` compiles and runs; and an ADR for the decision that matters most. Then test your own docs: could somebody
use the ring correctly from the comments alone? Solution: `challenge-ringbuf.zig`, `challenge-guide.md`, `challenge-adr-0001.md`.

## Documentation exercise

`man 7 man-pages` describes how a manual page is organized and says in which **order** its sections should appear. Find that list; check the section order of `man/tally.1` against it; then swap two sections in a copy and show
the order is no longer the conventional one. (What does the page say about writing section names in upper case?)

## Summary

- Different questions need different documents; the reference sits in doc comments next to the code, and the rest is cheaper to write and likelier to be wrong.
- Documentation can be tested: doc-comment coverage, examples compiled as tests, man pages and configuration references compared with the program, links checked, decision records checked for form.
- A checker is only trusted after it has been seen to fail: each one here has a control, and one control found a real gap in the checker.
- A version number is a promise. Semantic versioning says what each part means; the hard part is naming the interfaces, and the C interface (layouts and symbols) is the one that breaks silently.
- `apidiff.py` turns the policy into a check on three views (Zig API, C structures, exported symbols), each of which catches what the others miss.
- CI is a script you can run; the service adds a clean machine and a history. Pin the compiler and verify its checksum.
- Maintenance is mostly habits: pinned toolchain, a changelog written as you go, a release checklist with a check behind it, snapshots of old releases, and deleting what no one maintains.

**What to carry forward.** Project 6 of this book (a reusable systems component) is graded on exactly these things: public API design, ABI decisions, ownership, errors, testing, documentation, packaging and compatibility. Copy `tools/`, `ci/` and the layout of this chapter into it,
and adapt the checks to the project's own interfaces.
