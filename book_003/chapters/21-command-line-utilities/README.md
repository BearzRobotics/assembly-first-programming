# Chapter 21 — Command-Line Utilities

<!-- diagrams: 3 -->

**Prerequisites:** [Book 1, Chapter 21](../../../book_001/chapters/21-files/README.md) (files and standard input and output in assembly), [Book 2, Chapter 13](../../../book_002/chapters/13-system-and-library-interfaces/README.md) (watching the system-call boundary with `strace`), and in this book Chapters 2 (the system-call interface), 3 (Zig), 5 (processes: `fork`, `wait`, pipes) and 10 (files). Everything is Zig 0.17.1 on Linux x86-64, compared against GNU coreutils 9.7 and GNU grep 3.12 as installed on the author's Ubuntu.

**By the end of this chapter you can:**
- State the rules a Unix utility follows (standard streams, exit status, `tool: file: reason` diagnostics, options and operands) and write a small option parser that obeys them.
- Write a streaming filter that reads a file of any size with a fixed buffer, and say why `head` stops reading when it has its answer.
- Explain why a program must put SIGPIPE back to its default action, and show what happens if it does not.
- Build thirteen utilities (`cat head tail wc cut tr uniq sort grep seq basename true false`) in one Zig program of about 2,600 lines.
- Test them the strongest way a rewrite can be tested: against the original, on fixed cases and on random ones, and prove the test can fail.
- Name what a small suite leaves out, so nobody mistakes it for the real tools.

## 21.1 What a utility is

A Unix utility is a program with a very small contract. It reads bytes from **standard input** (descriptor 0) or from the files named on its command line; it writes its result to **standard output** (1) and its complaints to **standard error** (2); it ends with an **exit status**; and it does one job so that a shell can join it to others with `|`. Everything this chapter builds follows from that contract.

```text
                +--------------------------------------------+
   argv ------->|                                            |-----> fd 1  results   (a pipe, a file, a terminal)
  (options and  |   one utility: reads, transforms, writes   |
   operands)    |                                            |-----> fd 2  diagnostics  "tool: file: reason"
   fd 0 ------->|                                            |
   bytes in     +--------------------------------------------+
                                   |
                                   +--> exit status: 0 success, 1 failure, 2 usage error (sort, grep)
```

Nothing in the contract says "interactive", "colored" or "pretty". A utility's output is another program's input, so every byte it writes is part of an interface. That is why the tests in this chapter compare bytes.

The suite, the lines each tool takes (`wc -l src/*.zig`), and the idea each one is here to teach:

| Tool | What it does | The idea it carries |
|---|---|---|
| `cat` | copy files to standard output (`-n -b -s -E -T`) | streaming; formatting state that spans files |
| `head`, `tail` | the first or last lines or bytes | stopping early; a ring of recent lines |
| `wc` | count lines, words, bytes, characters | column layout; locale |
| `cut` | pick bytes or fields by position | list syntax; error messages |
| `tr` | translate, delete, squeeze bytes | sets, ranges, classes; no file operands |
| `uniq`, `sort` | adjacent duplicates; ordering lines | comparison functions; stability; keys |
| `grep` | lines that match a pattern | a small pattern matcher; three exit statuses |
| `seq`, `basename` | numbers; path text | arguments that look like options; text, not files |
| `true`, `false` | nothing | the exit status as the whole interface |

## 21.2 One program, many names

Thirteen separate executables would each need the start-up code, the option parser and the output buffer. The classic answer (BusyBox, and the coreutils' own `--enable-single-binary`) is one program that looks at its own name. `zu` does that: `zu cat FILE` runs the `cat` code, and so does a symbolic link called `cat` that points at `zu`.

<!-- listing: src/zu.zig:51-77 -->
<!-- listing: src/zu.zig:51-77 -->
```zig
pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const argv = try init.minimal.args.toSlice(arena);
    sys.defaultSigpipe();
    var name: []const u8 = baseName(argv[0]);
    var rest: []const cli.Arg = argv[1..];
    if (!isTool(name)) {
        if (rest.len == 0 or !isTool(rest[0])) {
            sys.eprint("usage: zu TOOL [ARGS...]   (tools: cat head tail wc cut tr uniq sort grep seq basename true false)\n", .{});
            sys.exit(2);
        }
        name = rest[0];
        rest = rest[1..];
    }
    var out: io.Out = .{ .tool = name };
    var ctx: Ctx = .{
        .tool = name,
        .gpa = init.gpa,
        .arena = arena,
        .args = rest,
        .env = init.minimal.environ.block.slice,
        .out = &out,
    };
    const status = dispatch(&ctx);
    out.flush();
    sys.exit(status);
}
```

Every tool has the same shape: `pub fn run(ctx: *zu.Ctx) u8`. The `Ctx` carries the tool's name (for diagnostics), an allocator, the arguments after the name, the environment, and the buffered output. The returned `u8` is the exit status. `main` flushes the output once and calls `exit_group` itself, so no tool can forget to.

Build and look at it:

<!-- run: readlink zu -->
```console
$ readlink zu
zig-out/bin/zu
```

<!-- run: ./zu cat data/greek.txt | head -n 3 -->
```console
$ ./zu cat data/greek.txt | head -n 3
alpha
beta
gamma
```

<!-- run[2]: ./zu nosuchtool -->
```console
$ ./zu nosuchtool
usage: zu TOOL [ARGS...]   (tools: cat head tail wc cut tr uniq sort grep seq basename true false)
```

The `make` that built it also made the link `./zu`, which every command below uses.

## 21.3 Arguments and options

Before any text processing, the one piece every tool shares. `src/cli.zig` is about 100 lines and implements the rules the coreutils follow (the same as `getopt_long` in the C library):

```text
   -abc          a cluster of short options (a, b, c)
   -n5  -n 5     option n with the argument 5 (attached or separate)
   --lines=5     a long option with an argument;  --lines 5 also works
   --li          any unique prefix of a long option is enough
   --            everything after this is an operand
   -             alone it is an operand: standard input
   file -n 3     options and operands may be mixed ("permutation")
```

The parser hands back one event at a time, an option (its index in the tool's table, and its argument) or an operand, so a tool is a loop over events:

<!-- listing: src/cli.zig:14-35 -->
<!-- listing: src/cli.zig:14-35 -->
```zig
pub const Spec = struct {
    short: u8 = 0,
    long: []const u8 = "",
    arg: bool = false, // takes an argument
};

pub const Event = union(enum) {
    opt: struct { idx: usize, arg: []const u8 },
    operand: Arg,
};

pub const Parser = struct {
    tool: []const u8,
    specs: []const Spec,
    args: []const Arg,
    i: usize = 0,
    cluster: []const u8 = "",
    only_operands: bool = false,

    fn usageHint(p: *const Parser) void {
        sys.eprint("Try '{s} --help' for more information.\n", .{p.tool});
    }
```

`next` is the cluster state machine; the long-option half looks the name up exactly first, then as a unique prefix:

```text
   next()
     |
     +-- inside a cluster ("-qn5", after q)?  yes --> take 'n'; it wants an argument?
     |                                                   rest of the cluster ("5") if any, else the next word
     |
     +-- next word w:  "--"  -> everything after is an operand
     |                 "-"   -> operand
     |                 "--x" -> long(): exact match, else unique prefix, else "unrecognized option"
     |                 "-xyz"-> start a cluster
     |                 other -> operand
```

The unit tests in the file (`zig build test`) pin each rule. What the user sees:

<!-- run: ./zu head -n2 data/greek.txt -->
```console
$ ./zu head -n2 data/greek.txt
alpha
beta
```

<!-- run: ./zu head --lin 2 data/greek.txt -->
```console
$ ./zu head --lin 2 data/greek.txt
alpha
beta
```

<!-- run: ./zu head data/greek.txt -n 1 -->
```console
$ ./zu head data/greek.txt -n 1
alpha
```

<!-- run[1]: ./zu head -n 2 -x data/greek.txt -->
```console
$ ./zu head -n 2 -x data/greek.txt
head: invalid option -- 'x'
Try 'head --help' for more information.
```

The first three spell the same request three ways; the last shows the diagnostic every tool prints for a bad option, in the same words GNU uses. `-x` was reported, and the status is 1.

> **Look it up.** The coreutils manual (`info coreutils`, node "Common options") lists the options every tool accepts and the exit-status convention; `man 3 getopt` documents the C parser whose behaviour `cli.zig` reproduces. Both are installed with the system. *Not fetched or cached for this chapter:* I checked the behaviour by experiment (§21.9), not by reading the manual line by line.

## 21.4 Standard input and output, streaming

The two types in `src/io.zig` carry the streaming rule. `Input` has a fixed 64 KiB buffer: `fill` reads a chunk when the buffer is empty, `chunk` shows the unread bytes, `consume` marks some used. `Out` collects output in another 64 KiB and writes it when full or when `main` flushes. A utility built on these costs 128 KiB whether it handles a 10-byte file or a 10 GB one.

`head` is the shortest honest example. Its loop for "the first N lines":

<!-- listing: src/head.zig:77-93 -->
<!-- listing: src/head.zig:77-93 -->
```zig
fn headLines(ctx: *zu.Ctx, in: *io.Input, count: io.Count) bool {
    if (count.sign != .minus) {
        var remaining = count.n;
        if (zu.config.bug.len > 0 and std.mem.eql(u8, zu.config.bug, "head_off_by_one")) remaining += 1;
        while (remaining > 0) {
            if (!(in.fill() catch return false)) return true;
            const c = in.chunk();
            if (std.mem.indexOfScalar(u8, c, '\n')) |nl| {
                ctx.out.write(c[0 .. nl + 1]);
                in.consume(nl + 1);
                remaining -= 1;
            } else {
                ctx.out.write(c);
                in.consume(c.len);
            }
        }
        return true;
```

(The line with `config.bug` belongs to §21.10's experiment; read past it.) It looks for a newline in the current chunk, writes up to it, and counts; when `remaining` reaches 0 the loop ends and **nothing more is read**.

```text
   zu head -n 3 file                         zu cat file
   ------------------                        ------------
   read  64 KiB  --> 3 lines found           read 64 KiB --> write
   (stop)                                    read 64 KiB --> write
                                             ...
                                             read -> 0 bytes (end of file) --> done
```

`strace` shows it. The file is 200,000 lines (2.2 MB; exercise 21.1 builds it):

<!-- run: python3 -c "open('/tmp/zu_big.txt','w').write(''.join(f'line {i}\n' for i in range(200000)))"; strace -f -e trace=read ./zu head -n 3 /tmp/zu_big.txt 2>&1 >/dev/null | grep -c 'read(3' -->
```console
$ python3 -c "open('/tmp/zu_big.txt','w').write(''.join(f'line {i}\n' for i in range(200000)))"; strace -f -e trace=read ./zu head -n 3 /tmp/zu_big.txt 2>&1 >/dev/null | grep -c 'read(3'
1
```

<!-- run: strace -f -e trace=read ./zu cat /tmp/zu_big.txt 2>&1 >/dev/null | grep -c 'read(3' -->
```console
$ strace -f -e trace=read ./zu cat /tmp/zu_big.txt 2>&1 >/dev/null | grep -c 'read(3'
36
```

One read for `head`, 36 for `cat` (35 data reads of at most 64 KiB and the read that returns 0 at the end). That is not a micro-optimization: it is what lets `yes | head -n 3` end. `yes` writes forever; `head` reads one chunk, prints three lines and exits; the pipe's read end closes. What happens to `yes` next is the subject of the next section.

### SIGPIPE: the signal a filter must not ignore

When a process writes to a pipe whose read end is closed, the kernel sends it **SIGPIPE**, and the default action of that signal is to end the process silently. That is the right behaviour for `cat big | head`: `cat` is no longer wanted. But Zig's start-up code installs a *do-nothing handler* for SIGPIPE (it prefers a failed `write` with `EPIPE` to a dead process; I read this off `strace -e trace=rt_sigaction`: the first call sets a handler, not `SIG_IGN`). So `zu` does one thing in `main`: `sys.defaultSigpipe()` puts the default action back. What the difference looks like (exercise 21.5 builds the variant without it):

<!-- run: bash -c './zu cat /dev/zero | head -c 4 | od -An -tx1; echo "cat status: ${PIPESTATUS[0]}"' -->
```console
$ bash -c './zu cat /dev/zero | head -c 4 | od -An -tx1; echo "cat status: ${PIPESTATUS[0]}"'
 00 00 00 00
cat status: 141
```

With the default action restored, `cat /dev/zero` is ended by the signal as soon as `head` is gone: the status 141 is 128 plus signal 13. Without it, `cat` would see `EPIPE`, print `cat: write error: Broken pipe` and exit with status 1: a noisy message for a normal situation. The same issue returns in Chapter 22, in a sharper form: a handler is reset by `execve`, so a command started by `exec` is fine, but a forked child that goes on running Zig code (a shell builtin in a pipeline) is not.

## 21.5 Exit codes and error reporting

Three rules, all checked by the tests:

1. **Status.** 0 means the job was done; 1 means something the user can name went wrong (a missing file, a bad number); 2 means a usage error in `sort` and `grep` (where 1 already means "out of order" and "no line matched"). Exercise 21.2 verifies a table of fifteen commands against GNU.
2. **Words.** A diagnostic is `tool: file: reason`, with the reason being the C library's text for the `errno` (`sys.strerror`). A utility keeps going after a failed operand and remembers to return 1 at the end: `cat a.txt nosuch b.txt` prints both existing files.
3. **Streams.** Results go to standard output, complaints to standard error, so `tool 2>/dev/null` and `tool >file` do what they say.

<!-- run[1]: ./zu cat data/greek.txt nosuch data/runs.txt | wc -l; ./zu cat nosuch -->
```console
$ ./zu cat data/greek.txt nosuch data/runs.txt | wc -l; ./zu cat nosuch
15
cat: nosuch: No such file or directory
cat: nosuch: No such file or directory
```

<!-- run[1]: ./zu head -n 1 nosuch -->
```console
$ ./zu head -n 1 nosuch
head: cannot open 'nosuch' for reading: No such file or directory
```

The second message surprised me: GNU `head` and `tail` say `cannot open 'nosuch' for reading: No such file or directory`, not `head: nosuch: No such file...` like `cat`. The differential test found that (§21.9) and the code now special-cases the two names in `io.openOperand`: the "same" message is not the same across tools, and nobody can tell without running the originals.

## 21.6 The tools

Each section: what to observe, then the one decision worth discussing. (The full sources are in `src/`; read them next to this text.)

### cat, head, tail

`cat` has two modes. With no formatting option it copies chunks untouched. With `-n`, `-b`, `-s`, `-E` or `-T` it processes the stream byte by byte **as one stream**, because GNU `cat -n a b` numbers across files and a file without a final newline joins the next file's first line:

<!-- run: printf 'x' > /tmp/zu_a; printf 'y\nz\n' > /tmp/zu_b; ./zu cat -n /tmp/zu_a /tmp/zu_b -->
```console
$ printf 'x' > /tmp/zu_a; printf 'y\nz\n' > /tmp/zu_b; ./zu cat -n /tmp/zu_a /tmp/zu_b
     1	xy
     2	z
```

`tail` must know the *last* N lines before it prints anything, so it keeps a ring of N lines (`lastLines`) and never the whole file; `tail -n +N` ("from line N") needs no memory at all, because it only skips. `head -n -3` ("all but the last 3") is the mirror image: it holds three lines back.

<!-- run: ./zu tail -n 3 data/greek.txt; ./zu tail -n +7 data/greek.txt; ./zu head -n -6 data/greek.txt -->
```console
$ ./zu tail -n 3 data/greek.txt; ./zu tail -n +7 data/greek.txt; ./zu head -n -6 data/greek.txt
zeta
eta
theta
eta
theta
alpha
beta
```

### wc: the layout rule

`wc` prints counts in columns, and the width is the rule people get wrong. Measured against GNU: the width is the number of digits in the **total size of the regular files named**; it is 7 when an operand is a pipe, a device or a directory; and with one file and one count there is no padding at all.

<!-- listing: src/wc.zig:107-118 -->
<!-- listing: src/wc.zig:107-118 -->
```zig
fn numberWidth(files: []const cli.Arg) usize {
    var width: usize = 1;
    var minimum: usize = 1;
    var total: u64 = 0;
    for (files) |f| {
        const k = if (std.mem.eql(u8, f, "-")) statKind(null, 0) else statKind(f, -1);
        const kk = k orelse continue;
        if (kk.regular) total += kk.size else minimum = 7;
    }
    while (total >= 10) : (total /= 10) width += 1;
    return @max(width, minimum);
}
```

<!-- run: ./zu wc data/greek.txt data/scores.csv -->
```console
$ ./zu wc data/greek.txt data/scores.csv
  8   8  46 data/greek.txt
  5   5  59 data/scores.csv
 13  13 105 total
```

<!-- run: ./zu wc -l data/greek.txt; ./zu wc -c < data/greek.txt; cat data/greek.txt | ./zu wc -->
```console
$ ./zu wc -l data/greek.txt; ./zu wc -c < data/greek.txt; cat data/greek.txt | ./zu wc
8 data/greek.txt
46
      8       8      46
```

A second finding from the differential test: GNU `wc -w` in the C locale treats byte `0xA0` as a word separator, together with the ASCII white space. I found it by feeding all 256 byte values through GNU `wc -w` one at a time, and the comment in `wc.zig` says so.

### cut, tr, uniq

`cut -f3,1` prints field 1 then field 3: the list is a *set of positions*, merged and sorted by `parseList`, and the output follows the input order. `tr` reads standard input only (it has no file operands) and builds a 256-entry table from its sets:

<!-- run: ./zu cut -d, -f3,1 data/scores.csv -->
```console
$ ./zu cut -d, -f3,1 data/scores.csv
name,score
ann,90
bob,85
cy,70
dee,
```

<!-- run: ./zu tr -cs 'A-Za-z' '\n' < data/words.txt | ./zu head -n 6 -->
```console
$ ./zu tr -cs 'A-Za-z' '\n' < data/words.txt | ./zu head -n 6
the
quick
brown
fox
jumps
over
```

<!-- run: ./zu uniq -c data/runs.txt; ./zu uniq -ci data/runs.txt -->
```console
$ ./zu uniq -c data/runs.txt; ./zu uniq -ci data/runs.txt
      1 ant
      2 bee
      3 cat
      1 Bee
      1 ant
      2 bee
      3 cat
      1 Bee
```

`uniq` compares only **adjacent** lines, which is why `sort | uniq` is the idiom. And in the second `uniq` above `Bee` joins its neighbour only with `-i`.

### sort

Three details decide whether a `sort` is correct:

1. **Comparison is by bytes** (the C locale). `LC_COLLATE` is ignored on purpose, because a collation order is a property of the user's locale files and the test must be reproducible (§21.8).
2. **Numeric order** reads a number the way `sort -n` does: blanks, a minus sign, digits, a point, digits; anything else ends it, and no digits means zero. `numOrder` compares without converting to a float, so `007` equals `7.0`.
3. **The last-resort comparison.** When all keys compare equal, GNU sort falls back to comparing whole lines, unless `-s` is given: equal keys are not left in input order by default.

<!-- run: ./zu sort -n data/numbers.txt | tr '\n' ' '; echo; ./zu sort -nu data/numbers.txt | tr '\n' ' '; echo; ./zu sort -t, -k2,2 -k3,3nr data/scores.csv -->
```console
$ ./zu sort -n data/numbers.txt | tr '\n' ' '; echo; ./zu sort -nu data/numbers.txt | tr '\n' ' '; echo; ./zu sort -t, -k2,2 -k3,3nr data/scores.csv
-3 2.5 9 9 10 100
-3 2.5 9 10 100
bob,blue,85
dee,blue,
ann,red,90
cy,red,70
name,team,score
```

The keys code is `keyOrder`:

<!-- listing: src/sort.zig:146-167 -->
<!-- listing: src/sort.zig:146-167 -->
```zig
fn keyOrder(s: *const Settings, a: Line, b: Line) std.math.Order {
    if (s.keys.len == 0) { // no -k: the whole line is the one key and the global options apply
        const ord = oneKey(a, b, s.global, true);
        return if (s.global.r) ord.invert() else ord;
    }
    for (s.keys) |k| {
        const o = if (any(k.o)) k.o else s.global; // a key with its own options ignores the global ones (GNU)
        const ord = oneKey(keyText(a, k, s.sep, o), keyText(b, k, s.sep, o), o, false);
        if (ord != .eq) return if (o.r) ord.invert() else ord;
    }
    return .eq;
}

fn oneKey(a: Line, b: Line, o: Opts, trim: bool) std.math.Order {
    var x = a;
    var y = b;
    if (o.b and trim) {
        x = std.mem.trimStart(u8, x, " \t");
        y = std.mem.trimStart(u8, y, " \t");
    }
    return if (o.n) numOrder(x, y) else if (o.f) foldOrder(x, y) else std.mem.order(u8, x, y);
}
```

### grep: a small pattern matcher

`grep` needs a pattern language. This one is a subset of POSIX basic regular expressions: `.`, bracket sets and classes, `*` after one item, `^` and `$` anchors, `\` to quote. The match is a backtracking walk over the compiled items:

<!-- listing: src/grep.zig:157-171 -->
<!-- listing: src/grep.zig:157-171 -->
```zig
fn matchHere(items: []const Item, eol: bool, line: []const u8, pos: usize) bool {
    if (items.len == 0) return !eol or pos == line.len;
    const it = &items[0];
    if (it.star) {
        var n: usize = 0;
        while (pos + n < line.len and it.matches(line[pos + n])) n += 1;
        while (true) {
            if (matchHere(items[1..], eol, line, pos + n)) return true;
            if (n == 0) return false;
            n -= 1;
        }
    }
    if (pos < line.len and it.matches(line[pos])) return matchHere(items[1..], eol, line, pos + 1);
    return false;
}
```

<!-- run: ./zu grep -n '^[a-e].*a$' data/greek.txt; ./zu grep -c e data/greek.txt data/words.txt -->
```console
$ ./zu grep -n '^[a-e].*a$' data/greek.txt; ./zu grep -c e data/greek.txt data/words.txt
1:alpha
2:beta
4:delta
7:eta
data/greek.txt:6
data/words.txt:4
```

Three statuses carry information: 0 a line matched, 1 none did, 2 an error (and with `-q` the first match ends the program with 0 even if a later operand is missing). What is **not** here is as important: no groups, no back-references, no `-E`, no `-r`, and GNU's "Binary file matches" rule (it prints that sentence instead of lines when the input looks binary; `zu grep` treats every file as text). A reader who needs those writes them in exercise form or uses the real `grep`.

### seq, basename, true, false

`seq -3 3`: a word that starts with `-` and a digit is a *number*, not an option, so `seq` has its own tiny argument loop instead of `cli.zig`. `basename` is text surgery and never touches the file system. `true` and `false` are 15 lines in all: their whole interface is the exit status.

<!-- run: ./zu seq -w 8 11 | tr '\n' ' '; echo; ./zu seq -s, 3 -1 -1; ./zu basename /usr/lib/zig/std.zig .zig; ./zu basename -a x/y/ p/q.c -->
```console
$ ./zu seq -w 8 11 | tr '\n' ' '; echo; ./zu seq -s, 3 -1 -1; ./zu basename /usr/lib/zig/std.zig .zig; ./zu basename -a x/y/ p/q.c
08 09 10 11
3,2,1,0,-1
std
y
q.c
```

## 21.7 Pipes: the tools as a language

Standard input and output make the tools composable. The word-frequency pipeline that Doug McIlroy wrote in 1986, made of nothing but `zu`:

<!-- run: ./zu cat data/words.txt | ./zu tr 'A-Z' 'a-z' | ./zu tr -cs 'a-z' '\n' | ./zu sort | ./zu uniq -c | ./zu sort -nr | ./zu head -n 4 -->
```console
$ ./zu cat data/words.txt | ./zu tr 'A-Z' 'a-z' | ./zu tr -cs 'a-z' '\n' | ./zu sort | ./zu uniq -c | ./zu sort -nr | ./zu head -n 4
      5 the
      2 quick
      2 fox
      2 brown
```

Seven processes, six pipes, no temporary file, each one doing a tiny job. In the shell of Chapter 22 you will see how those processes get connected.

```text
   zu cat --pipe--> zu tr --pipe--> zu tr --pipe--> zu sort --pipe--> zu uniq -c --pipe--> zu sort -nr --pipe--> zu head
   (each pipe: a 64 KiB kernel buffer; a full one blocks the writer, an empty one blocks the reader)
   when `head` exits, its pipe's read end closes and the writer before it gets SIGPIPE: the chain ends, right to left
```

## 21.8 Locale and Unicode: a caution

Everything above is bytes. Real text is characters, and the coreutils change behaviour with `LC_ALL`: `wc -m` counts characters in a UTF-8 locale and bytes in the C locale; `sort` uses the locale's collation (which is why `LC_ALL=C sort` is the habit when a script must be reproducible); `cut -c` and `tr` are byte-oriented in this suite, and `tr` with multibyte characters is a known trouble spot even in GNU.

<!-- run: LC_ALL=C ./zu wc -m -c data/utf8.txt; LC_ALL=C.UTF-8 ./zu wc -m -c data/utf8.txt; LC_ALL=C.UTF-8 wc -m -c data/utf8.txt -->
```console
$ LC_ALL=C ./zu wc -m -c data/utf8.txt; LC_ALL=C.UTF-8 ./zu wc -m -c data/utf8.txt; LC_ALL=C.UTF-8 wc -m -c data/utf8.txt
31 31 data/utf8.txt
22 31 data/utf8.txt
22 31 data/utf8.txt
```

The file has 31 bytes and 22 characters (three accented letters and three CJK characters take two and three bytes). `zu wc -m` decides by looking at `LC_ALL`, `LC_CTYPE`, `LANG` for the word `UTF-8`; it counts a character per non-continuation byte and does not validate, so invalid UTF-8 may be counted differently from GNU. `sort` here never consults the locale. These are choices, not oversights, and the chapter says so rather than pretend.

## 21.9 Testing against the original

The strongest test of a rewrite is the thing it rewrites. `difftest.py` runs each case through GNU and through `zu`, in a fresh copy of the same files, with `LC_ALL=C`, and compares standard output, the exit status and the diagnostics, byte for byte. Cases are written by hand (every option, every kind of input: no trailing newline, empty, a 100,000-byte line, all 256 byte values) and generated at random (seeded, so a failure replays).

<!-- run: python3 difftest.py --tool seq basename true false -->
```console
$ python3 difftest.py --tool seq basename true false
54 cases, 0 differ
```

The full run is `make test`: all the fixed cases (counted below) and 1,500 random ones. What it found while I wrote the tools (first run, `cat head tail wc`: 11 differences in 311 cases, then fewer):

- the wording of `head`/`tail` for a missing file (above) and `head -z`, which GNU accepts and `zu` does not (the case now probes `-Q`, an option GNU also rejects);
- `wc`: the 0xA0 separator, and a stray space after the counts when reading standard input with no operand;
- `cut`: the exact words for an invalid list (`invalid field value 'a'`, `fields are numbered from 1`, `only one list may be specified`);
- `tr`: `invalid character class 'foo'` names the class;
- `uniq a b`: the **second operand is an output file**, not a second input; GNU wrote `b` and `zu` complained;
- `grep -s` hides the messages about missing files; `seq 1 0 x` checks the zero increment before it looks at `x`.

<!-- run: python3 -c "import difftest, cases_more; print(len(difftest.cases()) + len(cases_more.cases()), 'fixed cases')" -->
```console
$ python3 -c "import difftest, cases_more; print(len(difftest.cases()) + len(cases_more.cases()), 'fixed cases')"
1712 fixed cases
```

Every one of these was a belief about the tool that the original corrected. That is the reason to test against it.

## 21.10 A test that cannot fail proves nothing

`make broken` builds three deliberately broken copies (`zu-broken`): `head` that prints one line too many, `sort` without its last-resort comparison, and `cut` that drops its last selected field. The same test must reject each:

<!-- run: ls out/broken-*/bin/zu-broken | wc -l; for b in head_off_by_one sort_unstable cut_skip_last; do python3 difftest.py --zu out/broken-$b/bin/zu-broken --tool head sort cut --expect-fail | tail -1 | sed 's/[0-9]* differ/N differ/'; done -->
```console
$ ls out/broken-*/bin/zu-broken | wc -l; for b in head_off_by_one sort_unstable cut_skip_last; do python3 difftest.py --zu out/broken-$b/bin/zu-broken --tool head sort cut --expect-fail | tail -1 | sed 's/[0-9]* differ/N differ/'; done
3
664 cases, N differ: the broken build was caught
664 cases, N differ: the broken build was caught
664 cases, N differ: the broken build was caught
```

The number of differing cases is not shown (it varies with which cases touch the broken tool); what matters is that each build is *caught*.

## 21.11 What this suite does not do

- No `-f` (follow) in `tail`, no `-z` (NUL-terminated lines) anywhere, no `--help` beyond one usage line, no `--version`.
- `sort`: no `-V`, `-h`, `-M`, `-R`, no `-m` (merge), no multi-file `--files0-from`, no external merge for inputs larger than memory (it reads everything).
- `grep`: no `-E`/`-P`/`-r`/`-w`/`-o`, no groups, no back-references, no binary-file rule, no colors.
- `seq`: integers only. `wc -m` and `-L`: UTF-8 only approximately. `cut -c` equals `-b`.
- No `sort`/`grep` collation or case rules beyond ASCII.

Each of these is a reasonable next exercise, and each is an example of "the original is bigger than you think".

## Guided exercises

Solutions are in `book_003/exercises/solutions/ch21/` (spoilers); `check_ch21.py` re-derives every one.

**21.1 Who stops reading?** Build the 200,000-line file and, with `strace -f -e trace=read`, count the `read`s on the file for `zu head -n 3`, `zu cat` and `zu tail -n 3`. Explain each number. (`ex1-answer.md`.)

**21.2 Exit statuses.** Run the fifteen commands of the table in `ex2-answer.md`'s first column with GNU and with `zu`, record the status of each, and explain why `sort -c` and `grep` use 1 and 2 as they do.

**21.3 Add `cat -v`.** `-v` shows non-printing bytes: control characters as `^X` (DEL as `^?`), bytes of 128 and up with an `M-` prefix. Tabs stay tabs unless `-T`. Make `-A` mean `-vET`. Check against GNU on a file with all 256 byte values. (`ex3/cat.zig`.)

**21.4 Count characters.** Run `wc -m` on `data/utf8.txt` under `LC_ALL=C` and `LC_ALL=C.UTF-8`, with GNU and with `zu`. Explain the two numbers, and say what `zu` would do with a stray byte `0xff`. (Answer in `check_ch21.py`'s comments and §21.8.)

**21.5 Remove the default SIGPIPE.** Delete the call to `sys.defaultSigpipe()`, rebuild, and run `zu cat /dev/zero | head -c 1`. What is printed, what is the status, and why did the pipeline above in §21.4 behave differently? (`ex5/zu.zig`.)

## Independent challenge

**21.6 `nl`.** Add `zu nl`: `nl [-b a|t|n] [-n ln|rn|rz] [-w N] [-s STRING] [-v N] [-i N] [FILE...]`. Defaults: number the non-empty lines, right-aligned in 6 columns, a tab after the number, start at 1, step 1. A line that is not numbered is preceded by blanks as wide as a number plus the separator. Make a differential test against GNU `nl` first (write the cases from the manual), then the code. (`challenge/nl.zig` passes 90 invocations; its registration in `zu.zig` is one line.)

## Documentation exercise

**21.7** Find in the coreutils documentation (`info coreutils 'wc invocation'`, or `man wc`) what `wc -L` means, and verify by experiment how it counts a tab. Write down the experiment and the number. (`doc-answer.md`.)

## Summary

A utility is a filter with a contract: streams, status, diagnostics, composition. The option parser is small (100 lines) and the rules are precise. A fixed 64 KiB buffer makes the tools work on any size of input, and stopping early is what lets `head` end a pipeline. SIGPIPE's default action must be restored, because Zig ignores it. The only believable test of a rewrite is a test against the original, and the test must be shown to fail.

## What to carry forward

- Chapter 22 builds the program that **starts** these tools: it connects their standard streams, passes them the right SIGPIPE disposition and collects their statuses.
- Chapter 31 (Project 1) assembles a larger utility suite and expects the habits of this chapter: one name per tool, the three statuses, and the differential test.
- Chapter 29 (debugging systems software) uses `strace` the way §21.4 did.
