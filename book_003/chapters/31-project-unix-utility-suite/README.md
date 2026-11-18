# Chapter 31 — Project 1: A Unix Utility Suite

<!-- diagrams: 4 -->

**Prerequisites:** [Chapter 2](../02-understanding-the-operating-system-interface/README.md) (system calls and errors), [Chapter 3](../03-zig-for-systems-programming/README.md) (Zig, the build system, tests), [Chapter 10](../10-files-and-filesystems/README.md) (files and the `sys.zig` layer) and Book 1's [chapter on testing](../../../book_001/chapters/22-debugging/README.md). Chapters 21 to 30 of this book (command-line utilities, shells, libraries, runtimes, toolchains, security, reliability, performance, debugging, documentation) go deeper into things this project touches; you do not need them first, and the project is a good place to find out which ones you want.

**By the end of this project you can:**
- Turn a written specification into four working command-line programs and prove that they meet it.
- Run the same acceptance tests against *any* implementation of the interface: yours, the reference's, a shell script on top of GNU coreutils.
- Say what is specified and what is not, and keep the two apart.
- Write a manual page whose options match the program, and test that they do.
- Read an acceptance failure as a message about the specification, the test or the program, and decide which.

This is a **project chapter**. It does not teach one new idea; it asks you to use many. It gives you a brief, a specification, milestones, an acceptance harness, a rubric, and a complete reference implementation to compare with when you are done (or stuck: the milestones say when to look). The exercises at the end are small; the project is the thing.

## 31.1 The brief

Build four small utilities in Zig 0.17.1, in the spirit of `cat`, `head`, `wc` and `grep`:

| Tool | Job |
|---|---|
| `zcat [-n] [-s] [FILE]...` | write files to standard output; number lines; squeeze repeated empty lines |
| `zhead [-n N] [-c N] [-q] [-v] [FILE]...` | the first lines or bytes of each file |
| `zwc [-l] [-w] [-c] [FILE]...` | count lines, words and bytes |
| `zgrep [-i] [-v] [-n] [-c] PATTERN [FILE]...` | print the lines that contain a fixed string |

Requirements:

1. **Behaviour** exactly as section 31.2 says. The acceptance tests in section 31.4 check it.
2. **System calls, not a runtime that hides them.** Open, read, write and close files yourself (Chapter 10's `sys.zig` is imported, not copied). Handle every error the calls can return and report it as the specification says. Read in chunks: no tool may need the whole input in memory except where a line must be (zgrep keeps one line at a time).
3. **Streaming where the specification says so.** `yes | zhead -n 3` must end.
4. **A manual page for each tool** (`man/NAME.1`), and a test that its options are the program's options (section 31.6).
5. **Tests of your own**: unit tests (`zig build test`) for the parts that have no file descriptors, and the acceptance suite.
6. **A design note** (one page): the decisions you made and why (section 31.5 is the reference's).

The sources are small: the reference is about 800 lines of Zig, `cli.zig` included. Plan one to two weeks of evenings.

## 31.2 The specification

*Where this text says "not specified", the acceptance tests contain no case, and any behaviour is acceptable.*

**Common to all four tools**

- Operands are file names. A lone `-`, or no file operand at all, means standard input. Standard input can be read only once: a second `-` finds it at its end.
- Options may be clustered (`-ns`), take their argument attached or separate (`-n5`, `-n 5`, `--lines=5`, `--lines 5`), and may follow operands. `--` ends the options. Every tool accepts `--help`, which prints a usage message that starts with `Usage: NAME ` and exits 0. Abbreviated long options are not specified.
- A **usage error** (an unknown option, a missing option argument, an argument given to a flag) prints `NAME: MESSAGE`, then `Try 'NAME --help' for more information.` to standard error, nothing to standard output, and exits 2. The messages are the GNU ones: `invalid option -- 'x'`, `unrecognized option '--foo'`, `option requires an argument -- 'n'`, `option '--lines' requires an argument`, `option '--number' doesn't allow an argument`.
- A **file that cannot be opened** prints `NAME: FILE: No such file or directory` (or the system's message for the error) to standard error, and the tool **goes on with the next file**. At the end the exit status is 1 (zgrep: 2). `zhead` words it `zhead: cannot open 'FILE' for reading: MESSAGE`.
- Commands are judged in the C locale (`LC_ALL=C`): bytes, not characters; ASCII case only.

**zcat.** The files are one stream, written in order. `-n` numbers every output line from 1, empty lines included, across files, as `%6d` followed by a tab; a last line without a newline gets its number and stays without one. `-s` replaces each run of empty lines by one (the squeezing is also across file boundaries). Without options the output is the input, byte for byte, binary included.

**zhead.** The first 10 lines of each file; `-n N` lines or `-c N` bytes, `N` a non-negative decimal number (anything else: `zhead: invalid number of lines: 'x'` (or `bytes`), exit 2). The last of `-n` and `-c` wins. With more than one file, or with `-v`, each file is preceded by `==> NAME <==` (standard input is named `standard input`) and a blank line separates files; `-q` suppresses headers; the last of `-q` and `-v` wins. A header is not printed for a file that could not be opened. Reads only what it needs. Negative counts are not specified; neither is a second `-`.

**zwc.** One line per file: the selected counts separated by one space, then a space and the name (no name when standard input is read with no operands), no padding. With no option all three, always in the order lines, words, bytes. A line is a newline byte; a word is a maximal run of bytes that are not space, `\t`, `\n`, `\v`, `\f`, `\r`. With more than one operand a last line `total` adds up the files that could be read.

**zgrep.** PATTERN is the first operand, a fixed string, not a regular expression; the empty string is in every line. With more than one file, each output line is prefixed `NAME:` (`(standard input):` for `-`). `-i` ignores ASCII case, `-v` selects the lines that do not contain the pattern, `-n` prefixes `LINENO:` (after the file name), `-c` prints only the count (`NAME:COUNT` with several files). A last line without a newline is printed with one. Exit status: 0 if some line was selected, 1 if none, 2 if an error occurred (a missing file, a usage error), even if lines were selected. With no pattern: exit 2. Binary input is not specified.

## 31.3 Design milestones

Do them in this order. After each one, run the acceptance suite for that tool (`--only NAME`) and see the failures go down.

| # | Milestone | You know it is done when |
|---|---|---|
| M1 | The option parser: clusters, attached and separate arguments, `--`, operands anywhere, the three error messages | unit tests of the parser pass |
| M2 | Output: a buffer and a `flush` that handles short writes and a closed pipe | `zcat` with no options matches `cat` on a binary file |
| M3 | `zcat` and `zwc` | the `zcat` and `zwc` cases pass |
| M4 | `zhead`, streaming | `yes \| zhead -n 3` ends; its cases pass |
| M5 | `zgrep`: lines that cross chunk boundaries | its cases pass, random cases too |
| M6 | Manual pages, `--help`, the design note | `check_man.py` passes |

```text
   argv ──> Parser ──> options + operands
                           │
            ┌──────────────┴───────────────┐
            v                              v
      for each operand:               option flags
      Source.open(path) ──> read(64 KiB) ──> tool logic ──> Out.write ──> (buffer 64 KiB) ──> write(1, ...)
            │                                  │
            └── error: message to fd 2 ─────────┴── status for the end
```

The diagram is the same for all four: only the box "tool logic" changes. That is why the reference has one `cli.zig` and four short files.

## 31.4 The acceptance tests

`accept.py` is the harness. It does not know your language: it runs `DIR/zcat`, `DIR/zhead`, `DIR/zwc` and `DIR/zgrep`, in a fresh directory with files it creates, with a time limit, and compares standard output (byte for byte), standard error and the exit status with what `model.py` says they must be. `model.py` is the specification of section 31.2 written as a Python program; it is the oracle. Run the suite on the reference:

<!-- run: python3 accept.py --list -->
```text
$ python3 accept.py --list
113 cases
```

<!-- expect: python3 accept.py --list => 113 cases -->

That is 113 cases, fixed (the list is in `accept.py`). Run it:

<!-- run: python3 accept.py -q -->
```text
$ python3 accept.py -q
113 of 113 cases pass
```

Point it at your own build with `make accept BIN=/path/to/your/bin` or `python3 accept.py --bin DIR`. Random cases (seeded, so a failure repeats) widen the net: `--random 100` makes 100 random commands per tool, from option subsets, operand lists with missing files and `-`, and files made of words, spaces, tabs and newlines.

### Three implementations

A test suite that only the program it was written beside has passed proves little. This chapter runs it against three:

1. **The reference**, in Zig (`zig-out/bin`).
2. **`alt/`**, a second implementation of the same interface that is a few lines of shell on top of GNU `cat`, `head`, `wc` and `grep` (`alt/_lib.sh` renames the program in the error messages and gives the usage errors status 2). It is the independent check on the *suite*: when `alt/` disagrees with `model.py`, either the model or the GNU program is doing something the specification did not mean. Section 31.7 lists what that found.
3. **`broken/`**, two deliberately wrong programs (a `zwc` that thinks only a space ends a word; a `zhead` that prints one line too many). The suite must reject them; `make test` fails if it does not.

```text
                     ┌────────────── accept.py ──────────────┐
                     │  files, args, stdin ──> run ──> compare │ <── model.py (the specification)
                     └───────┬───────────────┬───────────────┬─┘
                             v               v               v
                      zig-out/bin/        alt/            broken/
                      the reference   (coreutils)     (must be rejected)
                      must pass         must pass        must FAIL
```

<!-- run: python3 accept.py --bin alt -q -->
```text
$ python3 accept.py --bin alt -q
113 of 113 cases pass
```

<!-- run: ACCEPT_TIMEOUT=5 python3 accept.py --bin broken --only zwc -q -->
```text
$ ACCEPT_TIMEOUT=5 python3 accept.py --bin broken --only zwc -q
FAIL  13  zwc ws
      standard output differs
      expected b'2 8 17 ws\n'
      got      b'2 4 17 ws\n'
23 of 24 cases pass
```

<!-- expect: python3 accept.py --bin broken --only zwc -q => 23 of 24 cases pass -->

The broken `zwc` fails exactly one of 24 cases: **23 of 24 cases pass** and the suite is red. That is thin: it is Exercise 2.

## 31.5 The reference implementation

The reference is in `src/`. The design note, in six decisions.

**1. One shared module.** `cli.zig` holds the parser, the buffered output, the input source and the error texts; the four programs import it. The parser has no allocation and knows nothing about files:

<!-- listing: src/cli.zig:20-89 -->
```zig
pub const Parser = struct {
    name: []const u8,
    table: []const Opt,
    args: []const []const u8,
    i: usize = 0,
    cluster: []const u8 = "", // the rest of a `-abc` argument being unpacked
    only_operands: bool = false,

    pub fn init(name: []const u8, table: []const Opt, args: []const []const u8) Parser {
        return .{ .name = name, .table = table, .args = args };
    }

    /// The next option or operand; null at the end; error.Usage after the message has been printed to standard error.
    pub fn next(p: *Parser) error{Usage}!?Item {
        if (p.cluster.len > 0) return p.shortFromCluster();
        if (p.i >= p.args.len) return null;
        const a = p.args[p.i];
        p.i += 1;
        if (p.only_operands or a.len < 2 or a[0] != '-') return .{ .operand = a };
        if (std.mem.eql(u8, a, "--")) {
            p.only_operands = true;
            return p.next();
        }
        if (a[1] == '-') return p.long(a[2..]);
        p.cluster = a[1..];
        return p.shortFromCluster();
    }

    fn shortFromCluster(p: *Parser) error{Usage}!?Item {
        const c = p.cluster[0];
        p.cluster = p.cluster[1..];
        for (p.table, 0..) |o, idx| {
            if (o.short != c) continue;
            if (!o.arg) return .{ .opt = .{ .index = idx, .arg = null } };
            if (p.cluster.len > 0) { // -n5
                const v = p.cluster;
                p.cluster = "";
                return .{ .opt = .{ .index = idx, .arg = v } };
            }
            if (p.i >= p.args.len) return p.fail("option requires an argument -- '{c}'", .{c});
            p.i += 1;
            return .{ .opt = .{ .index = idx, .arg = p.args[p.i - 1] } };
        }
        return p.fail("invalid option -- '{c}'", .{c});
    }

    fn long(p: *Parser, text: []const u8) error{Usage}!?Item {
        const eq = std.mem.indexOfScalar(u8, text, '=');
        const key = if (eq) |e| text[0..e] else text;
        for (p.table, 0..) |o, idx| {
            if (o.long.len == 0 or !std.mem.eql(u8, o.long, key)) continue;
            if (!o.arg) {
                if (eq != null) return p.fail("option '--{s}' doesn't allow an argument", .{key});
                return .{ .opt = .{ .index = idx, .arg = null } };
            }
            if (eq) |e| return .{ .opt = .{ .index = idx, .arg = text[e + 1 ..] } };
            if (p.i >= p.args.len) return p.fail("option '--{s}' requires an argument", .{key});
            p.i += 1;
            return .{ .opt = .{ .index = idx, .arg = p.args[p.i - 1] } };
        }
        return p.fail("unrecognized option '--{s}'", .{key});
    }

    fn fail(p: *Parser, comptime fmt: []const u8, args: anytype) error{Usage} {
        var buf: [256]u8 = undefined;
        const msg = std.fmt.bufPrint(&buf, fmt, args) catch "usage error";
        eprint("{s}: {s}\nTry '{s} --help' for more information.\n", .{ p.name, msg, p.name });
        return error.Usage;
    }
};
```

**2. System calls through `sys.zig`.** `Source.open` is `sys.open` with a path copied into a zero-terminated buffer; `Source.read` is `sys.read` that retries on `EAGAIN`. Errors become Zig errors named after the errno (`error.ENOENT`) and `cli.strerror` maps them to the glibc messages the acceptance tests compare with.

<!-- listing: src/cli.zig:156-178 -->
```zig
pub const Source = struct {
    fd: sys.Fd,
    is_stdin: bool,

    pub fn open(path: []const u8) sys.Error!Source {
        if (std.mem.eql(u8, path, "-")) return .{ .fd = 0, .is_stdin = true };
        var buf: [4096]u8 = undefined;
        if (path.len >= buf.len) return error.ENAMETOOLONG;
        @memcpy(buf[0..path.len], path);
        buf[path.len] = 0;
        const fd = try sys.open(buf[0..path.len :0], .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
        return .{ .fd = fd, .is_stdin = false };
    }
    pub fn read(s: Source, buf: []u8) sys.Error!usize {
        while (true) return sys.read(s.fd, buf) catch |e| switch (e) {
            error.EAGAIN => continue,
            else => return e,
        };
    }
    pub fn close(s: Source) void {
        if (!s.is_stdin) sys.close(s.fd);
    }
};
```

**3. Output is buffered by us.** `Out` collects up to 64 KiB and writes it in one call; a write that fails (the reader of the pipe went away) ends the program with status 1, quietly. Measured with `strace` (Exercise 1): a 1 MiB file costs 17 reads and 16 writes, where unbuffered line-by-line output would cost one write for each of its 87,381 lines.

<!-- listing: src/cli.zig:123-153 -->
```zig
pub const Out = struct {
    buf: [65536]u8 = undefined,
    len: usize = 0,

    pub fn flush(o: *Out) void {
        var off: usize = 0;
        while (off < o.len) {
            const n = sys.write(1, o.buf[off..o.len]) catch exit(1);
            off += n;
        }
        o.len = 0;
    }
    pub fn write(o: *Out, bytes: []const u8) void {
        if (bytes.len > o.buf.len - o.len) o.flush();
        if (bytes.len > o.buf.len) {
            sys.writeAll(1, bytes) catch exit(1);
            return;
        }
        @memcpy(o.buf[o.len..][0..bytes.len], bytes);
        o.len += bytes.len;
    }
    pub fn byte(o: *Out, c: u8) void {
        if (o.len == o.buf.len) o.flush();
        o.buf[o.len] = c;
        o.len += 1;
    }
    pub fn print(o: *Out, comptime fmt: []const u8, args: anytype) void {
        var b: [512]u8 = undefined;
        o.write(std.fmt.bufPrint(&b, fmt, args) catch b[0..]);
    }
};
```

**4. Chunk boundaries are the bug factory.** A line can be cut anywhere by the 64 KiB read. `zgrep` therefore collects bytes in a line buffer until it sees `\n`; `zwc` carries "am I inside a word" from one chunk to the next; `zcat -n` carries "am I at the start of a line". Each has a unit test that feeds the input in pieces:

<!-- listing: src/zwc.zig:27-46 -->
```zig
const Counts = struct {
    lines: u64 = 0,
    words: u64 = 0,
    bytes: u64 = 0,
    in_word: bool = false,

    fn add(c: *Counts, chunk: []const u8) void {
        c.bytes += chunk.len;
        for (chunk) |b| {
            if (b == '\n') c.lines += 1;
            const space = b == ' ' or (b >= '\t' and b <= '\r');
            if (space) {
                c.in_word = false;
            } else if (!c.in_word) {
                c.in_word = true;
                c.words += 1;
            }
        }
    }
};
```

**5. The model is not the program.** `zcat`'s state machine is small enough to read whole:

<!-- listing: src/zcat.zig:34-52 -->
```zig
fn feed(st: *State, chunk: []const u8, out: anytype) void {
    if (!st.number and !st.squeeze) return out.write(chunk);
    for (chunk) |c| {
        if (st.at_line_start) {
            if (c == '\n') {
                if (st.squeeze and st.prev_empty) continue; // a second empty line in a row: drop it
                if (st.number) numberLine(st, out);
                out.byte('\n');
                st.prev_empty = true;
                continue;
            }
            if (st.number) numberLine(st, out);
            st.at_line_start = false;
            st.prev_empty = false;
        }
        out.byte(c);
        if (c == '\n') st.at_line_start = true;
    }
}
```

Its states, as a picture:

```text
   at line start ─ "\n" ─> (squeeze and previous line empty? drop it)
        │                   otherwise: [number] "\n", previous line is now empty
        └─ any other byte ─> [number] then the byte; now inside a line
   inside a line ─ "\n" ─> write it; at line start again
```

**6. `zhead` stops early.** It counts newlines (or bytes) in each chunk, writes the part that belongs to the output and stops reading when the count reaches zero. That is how `yes | zhead -n 3` ends: `yes` is killed by `SIGPIPE` the next time it writes.

<!-- listing: src/zhead.zig:32-47 -->
```zig
fn take(mode: Mode, chunk: []const u8, remaining: *u64) usize {
    switch (mode) {
        .bytes => {
            const n: usize = @intCast(@min(@as(u64, chunk.len), remaining.*));
            remaining.* -= n;
            return n;
        },
        .lines => {
            var i: usize = 0;
            while (remaining.* > 0 and i < chunk.len) : (i += 1) {
                if (chunk[i] == '\n') remaining.* -= 1;
            }
            return i;
        },
    }
}
```

```text
   yes ──pipe──> zhead -n 3
    │                │ read 64 KiB, find 3 newlines, write 6 bytes, close, exit
    │ write fails:   v
    └─ SIGPIPE ──> yes ends        (a zhead that reads to the end would keep yes writing for ever)
```

The whole suite, in lines:

<!-- expect: wc -l src/cli.zig src/zcat.zig src/zhead.zig src/zwc.zig src/zgrep.zig => 810 total -->

`wc -l` over the five files prints a last line `810 total`: tests and comments included.

## 31.6 Manual pages, and the documentation requirement

Each tool has `man/NAME.1` in the `man(7)` macros. A manual page is part of the program: when the options change the page must. `check_man.py` makes that a test: it asks each program for `--help`, takes every option listed there (short and long), and requires the page to contain it; it runs `groff -man -ww` and requires no warning; and it requires the sections NAME, SYNOPSIS and EXIT STATUS.

<!-- run: python3 check_man.py -->
```text
$ python3 check_man.py
pass zcat: 3 options in --help, all in the page
pass zhead: 5 options in --help, all in the page
pass zwc: 4 options in --help, all in the page
pass zgrep: 5 options in --help, all in the page
```

Read one rendered (the exact layout depends on your `man`, so this block is not checked):

```text
$ MANWIDTH=70 man -l man/zwc.1 | col -bx | sed -n 1,22p
ZWC(1)                      User Commands                      ZWC(1)

NAME
       zwc - count lines, words and bytes

SYNOPSIS
       zwc [-lwc] [FILE]...

DESCRIPTION
       Print  the  line, word and byte counts of each FILE, separated
       by one space, followed by the file name (none for standard in‐
       put read without operands), and a final line total if there is
       more than one FILE. With no option  print  all  three  counts;
       otherwise  only  the selected ones, always in the order lines,
       words, bytes.

       A line is counted for each newline byte. A word is  a  maximal
       run  of  bytes that are not white space; white space is space,
       tab, newline, vertical tab, form feed and carriage return.

       -l, --lines
              Print the line counts.
```

Documentation you must also write: the design note (section 31.5 is the model), and a README with the build command, the `make accept` command, and the list of things your version does not do.

## 31.7 What the tests found (and what I got wrong)

The acceptance suite was run against GNU coreutils before it was trusted. Everything it found is a lesson in specifying:

- **Byte 160 is white space for GNU `wc`.** In the C locale `wc -w` splits words at 0xA0 as well as at the six `isspace` bytes. The first suite had a case with all 256 byte values; coreutils counted 10 words where the model counted 7. The suite now compares only lines and bytes for binary input, and the specification keeps `isspace` (Exercise 3).
- **GNU `grep -v ''` does not open the files.** The pattern matches every line, so `-v` can select nothing, and GNU stops before it opens anything: no error for a missing file, and `-c` prints nothing at all. The specification says errors are reported; the random cases avoid the corner.
- **A second `-` for `zhead`.** GNU `head` leaves a seekable standard input positioned after what it printed, so a second `-` continues; a pipe cannot (Exercise 4). Not specified, so not tested.
- **My own model was wrong about standard input.** I first had the model give the same bytes to every `-`. A real process reads standard input once. The reference and coreutils agreed with each other and disagreed with the model; the model was the bug.
- **Two cases went away.** The first list had `zhead -c -1` (GNU accepts a negative count: "all but the last byte") and a `zgrep` case on a file with NUL bytes (GNU prints `Binary file matches`). Both are now "not specified" in section 31.2.
- **A control that nearly filled the disk.** My first "broken" `zhead` read all of its input into a temporary file before looking at it, to show that it would hang on `yes |`. The harness killed the shell after its time limit but not the `cat`; two orphans wrote `yes` output into `/tmp` until the root file system was full (114 GB, found when an unrelated write failed with "No space left on device"; I deleted the files and the machine recovered). The harness now starts each command in its own process group and kills the whole group on a timeout, and the control is a program that does no harm: it prints one line too many.

## 31.8 Test plan and rubric

Your test plan has four layers, and the rubric below scores what you can show for each:

| Layer | What it checks | Where |
|---|---|---|
| Unit | parser, counters, line scanner, no file descriptors | `zig build test` |
| Acceptance, fixed | the specification, case by case | `accept.py` |
| Acceptance, random | combinations nobody listed | `accept.py --random N` |
| Controls | that the suite can fail | `broken/` |

| Criterion | Points | Full marks |
|---|---|---|
| Acceptance: all fixed cases | 30 | 113 of 113 |
| Acceptance: random cases (several seeds) | 10 | 0 failures in 5 runs of `--random 200` |
| Errors and exit statuses | 10 | every message and status of 31.2, without a crash on an unreadable file |
| Streaming and memory | 10 | `yes \| zhead -n 3` ends; a 1 GiB file does not need 1 GiB of memory |
| Manual pages | 10 | `check_man.py` passes; each page also says what is not specified |
| Unit tests | 10 | each tool's logic tested without a file descriptor, including a chunk boundary |
| Design note | 10 | names three decisions, says why, and one thing you would change |
| Honesty | 10 | a list of what it does not do; no claim the tests do not support |

Below 70, read section 31.5, fix the weakest row, and run it again.

## 31.9 Guided exercises

Each is a small, closed question about the reference. Do them before or during the milestones.

1. **Count the system calls.** With `strace`, count the `read` calls on the input and the `write` calls on standard output made by `zcat`, `zcat -n` and GNU `cat` for a file of 1,048,572 bytes (87,381 numbered lines). Explain each number.
2. **A sharper case.** The suite rejects `broken/zwc` with one case. Write a second case that separates it from the correct programs (standard input `a<TAB>b`), and show the three implementations' verdicts.
3. **Which bytes separate words?** Find every byte value that GNU `wc -w` treats as a word separator in the C locale, and compare with the specification. What do you decide?
4. **Where GNU `head` goes beyond the specification.** Find three behaviours of GNU `head` that the specification of `zhead` leaves out, with a command for each.

## 31.10 Independent challenge: a fifth tool

Add **`zuniq [-c] [-d] [-i] [FILE]`**: write the lines of FILE (or standard input), collapsing each run of identical adjacent lines to its first; `-c` prefixes each line with its count as `%7d` and a space; `-d` prints only lines that occurred more than once (once each); `-i` ignores ASCII case. A last line without a newline is written with one. One operand at most (more than one: not specified). Do it the way this chapter did: add the model, the acceptance cases and random cases, the implementation, a manual page, and cross-check against GNU `uniq` through the same wrapper. Report any case on which your program and `uniq` differ and say which is right for your specification.

## 31.11 Documentation exercise

`man 3 getopt` describes how `getopt` treats an operand that comes before an option. Find the sentence that says when scanning stops, then verify with an experiment what GNU `cat` does for `cat FILE -n` with and without `POSIXLY_CORRECT` in the environment. What does `zcat` do? Decide whether the specification should say, and what two lines of `cli.Parser` would change it.

## 31.12 Summary and what to carry forward

- A specification is the contract; tests are only evidence. Write the contract first, say what it leaves open, and leave those cases out of the tests.
- Test the tests: run the suite against a program that is right for different reasons (coreutils) and against programs that are wrong (the controls). Both taught more than the reference did.
- Buffers, chunk boundaries and error paths are where small utilities go wrong, and what they have in common is that the unit tests must be able to feed a program its input in pieces without a file descriptor.
- Anything that can run unbounded needs a bound in the test harness too: my first control filled a disk.
- Carry forward: `cli.zig` and the acceptance-harness pattern (a model, a fixed list, a random list, controls) are reused by Chapter 32 (a supervisor judged by its observable behaviour) and Chapter 33 (a tool judged against fixture images).
