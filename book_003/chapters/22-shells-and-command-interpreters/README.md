# Chapter 22 — Shells and Command Interpreters

<!-- diagrams: 3 -->

**Prerequisites:** [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (reading a program's system calls and signals), [Chapter 5](../05-processes-and-threads/README.md) of this book (`fork`, `execve`, `wait4`, pipes, signals), [Chapter 21](../21-command-line-utilities/README.md) (the utilities a shell starts, SIGPIPE, exit statuses). Everything is Zig 0.17.1 on Linux x86-64; the reference shell for every comparison is dash 0.5.12, the `/bin/sh` of this Ubuntu.

**By the end of this chapter you can:**
- Say what a shell does in four stages (lex, parse, expand, execute) and show each stage in running code.
- Explain quoting as a property of *bytes*, and why only unquoted expansion results are split and globbed.
- Build a process, a pipeline and a redirection from `fork`, `execve`, `pipe2`, `dup2` and `wait4`, and read the same system calls in an `strace`.
- Explain job control: process groups, the foreground group of a terminal, `SIGTSTP`, `SIGCONT`, and why a shell ignores some signals that its children must not.
- Build a shell of about 2,600 lines that agrees with dash on more than 1,700 test scripts, and know exactly where it does not.

## 22.1 What a shell does

A shell is a program that reads text and turns it into processes. It is also a programming language, but the part that makes it a shell is the loop:

```text
   text --lex--> tokens --parse--> tree --expand--> words --execute--> processes, files, a status
   "ls *.c | wc -l > n"   2 simple commands in a pipeline   ls a.c b.c   fork pipe2 dup2 execve wait4
```

Everything surprising about shells comes from the order of those stages. Quote removal happens during *expansion*, so the lexer must keep quotes. Globbing happens after splitting, so a `*` that came from a quoted string must be remembered as quoted. A redirection is part of the *command*, not of the word list, so `echo a > f b` is `echo a b` with output to `f`.

`zish` is built the same way, one file per stage:

| File | Lines | Stage |
|---|---|---|
| `lexer.zig` | 221 | text to tokens; words keep their quotes |
| `parser.zig` | 373 | tokens to a tree (recursive descent) |
| `expand.zig` | 434 | words to strings: parameters, substitutions, splitting, globbing |
| `shell.zig` | 841 | execution, redirections, pipelines, jobs, arithmetic |
| `builtins.zig` | 379 | the commands that must run inside the shell |
| `sys.zig`, `zish.zig` | 226, 131 | system calls; `main` and the interactive loop |

Run it three ways: `zish -c 'text'`, `zish script.sh args`, or `zish` with commands on standard input (a terminal gives prompts and job control).

<!-- run: readlink zish; ./zish -c 'echo hello from the shell; echo $((6*7))' -->
```console
$ readlink zish; ./zish -c 'echo hello from the shell; echo $((6*7))'
zig-out/bin/zish
hello from the shell
42
```

## 22.2 Lexing and quoting

The lexer's output is a token stream: words, I/O numbers (the `2` of `2>&1`), operators (`| || & && ; ( ) < > >> <& >&`) and newlines. The important choice is what a **word** is: the lexer returns it *raw*, with its quotes and `$` text exactly as typed. It only has to find where the word ends, and that depends on quoting:

<!-- listing: src/lexer.zig:104-132 -->
<!-- listing: src/lexer.zig:104-132 -->
```zig
    fn scanWord(l: *Lexer) LexError!void {
        while (l.pos < l.src.len) {
            const c = l.src[l.pos];
            if (isBreak(c)) return;
            switch (c) {
                '\\' => {
                    if (l.pos + 1 >= l.src.len) {
                        l.pos += 1;
                        return;
                    }
                    l.pos += 2;
                },
                '\'' => {
                    const e = std.mem.indexOfScalarPos(u8, l.src, l.pos + 1, '\'') orelse return error.Incomplete;
                    l.pos = e + 1;
                },
                '"' => try l.scanDouble(),
                '`' => {
                    l.pos += 1;
                    while (true) {
                        if (l.pos >= l.src.len) return error.Incomplete;
                        if (l.src[l.pos] == '\\') l.pos += 1 else if (l.src[l.pos] == '`') break;
                        l.pos += 1;
                    }
                    l.pos += 1;
                },
                '$' => try l.scanDollar(),
                else => l.pos += 1,
            }
```

A backslash takes the next byte with it; single quotes run to the next single quote; double quotes (`scanDouble`) end at the next unescaped double quote but may contain `$(...)` and backticks, which may contain more quotes; `$(`, `$((` and `${` are scanned as units. Unterminated quotes are not an error but `error.Incomplete`: the interactive shell answers with the `> ` prompt and reads another line. What the user sees:

<!-- run: ./zish -c "echo 'a  b' \"c  d\" e\\ f g'h i'j" -->
```console
$ ./zish -c "echo 'a  b' \"c  d\" e\\ f g'h i'j"
a  b c  d e f gh ij
```

<!-- run: ./zish -c 'echo "unterminated'; echo "status=$?" -->
```console
$ ./zish -c 'echo "unterminated'; echo "status=$?"
status=2
zish: syntax error: unexpected end of input
```

## 22.3 Parsing

The grammar is POSIX shell, the part that fits in a chapter:

```text
   list     := and_or { (';' | '&' | NEWLINE) and_or }
   and_or   := pipeline { ('&&' | '||') pipeline }
   pipeline := ['!'] command { '|' command }
   command  := simple | compound { redirect }
   compound := '{' list '}' | '(' list ')' | if | while | until | for
   simple   := { NAME=word | redirect } { word | redirect }
   redirect := [n] ('<' | '>' | '>>' | '<&' | '>&') word
```

Each rule is a function of `parser.zig`; `parseAndOr` shows the style (one token of look-ahead, `error.Incomplete` when the input ends inside a construct):

<!-- listing: src/parser.zig:137-153 -->
<!-- listing: src/parser.zig:137-153 -->
```zig
    fn parseAndOr(p: *Parser) ParseError!*Node {
        const first = try p.parsePipeline();
        var rest: std.ArrayList(AndOrRest) = .empty;
        while (p.tok == .op and (p.tok.op == .andand or p.tok.op == .oror)) {
            const is_and = p.tok.op == .andand;
            try p.advance();
            try p.skipNewlines(); // a line may end after && or ||
            if (p.tok == .eof) return error.Incomplete;
            try rest.append(p.arena, .{ .is_and = is_and, .node = try p.parsePipeline() });
        }
        if (rest.items.len == 0) return first;
        const n = try p.arena.create(Node);
        n.* = .{ .andor = .{ .first = first, .rest = rest.items } };
        return n;
    }

    fn parsePipeline(p: *Parser) ParseError!*Node {
```

The tree has one node type per construct:

<!-- listing: src/parser.zig:28-39 -->
<!-- listing: src/parser.zig:28-39 -->
```zig
pub const Node = union(enum) {
    simple: struct { assigns: []Assign, words: []const []const u8, redirs: []Redir },
    pipeline: struct { negate: bool, cmds: []*Node },
    andor: struct { first: *Node, rest: []AndOrRest },
    list: []ListItem,
    if_: struct { conds: []*Node, bodies: []*Node, else_body: ?*Node },
    loop: struct { cond: *Node, body: *Node, until: bool },
    for_: struct { name: []const u8, words: ?[]const []const u8, body: *Node },
    group: *Node,
    subshell: *Node,
    redirected: struct { inner: *Node, redirs: []Redir },
};
```

One property is easy to miss. `parseTop` returns **one top-level list at a time**, and the shell runs it before it parses the next. A script's early lines therefore run even if a later line has a syntax error, exactly as in dash:

<!-- run[2]: printf 'echo one\necho (\necho three\n' | ./zish -->
```console
$ printf 'echo one\necho (\necho three\n' | ./zish
one
zish: syntax error: unexpected token
```

## 22.4 Expansion

For each word of a simple command the shell performs, in this order: tilde expansion; parameter (`$x`, `${x:-d}`, `$?`), command (`$(...)`) and arithmetic (`$((...))`) substitution; **field splitting** of the results of the unquoted ones; **pathname expansion** of fields that contain an unquoted `*`, `?` or `[`; and quote removal. The implementation keeps, for every byte it collects, a flag *was this byte quoted*; that single flag is what makes the rules fall out:

<!-- listing: src/expand.zig:32-42 -->
<!-- listing: src/expand.zig:32-42 -->
```zig
    fn splitText(b: *Builder, bytes: []const u8) !void {
        if (!b.split_enabled) return b.lit(bytes, true);
        for (bytes) |c| {
            if (c == ' ' or c == '\t' or c == '\n') {
                try b.endField();
            } else {
                try b.cur.append(b.a, c);
                try b.curq.append(b.a, false);
                b.has = true;
            }
        }
```

`splitText` is the whole of field splitting for the default `IFS`: an unquoted expansion result is cut at blanks, tabs and newlines; a quoted one (`lit(..., true)`) never is. And `glob` only treats a byte as a pattern character if its flag says *unquoted*.

<!-- run: cd data; x='a   b  c'; ../zish -c 'x="a   b  c"; for w in $x; do echo "[$w]"; done; for w in "$x"; do echo "[$w]"; done' -->
```console
$ cd data; x='a   b  c'; ../zish -c 'x="a   b  c"; for w in $x; do echo "[$w]"; done; for w in "$x"; do echo "[$w]"; done'
[a]
[b]
[c]
[a   b  c]
```

<!-- run: cd data; ../zish -c 'echo *.txt "*.txt" sub/*.c [ab].txt nomatch*; x="*.txt"; echo $x "$x"' -->
```console
$ cd data; ../zish -c 'echo *.txt "*.txt" sub/*.c [ab].txt nomatch*; x="*.txt"; echo $x "$x"'
a.txt b.txt list.txt *.txt sub/x.c sub/y.c a.txt b.txt nomatch*
a.txt b.txt list.txt *.txt
```

The forms: `${x:-d}` (default), `${x:+alt}`, `${x:=d}` (assign), `${#x}` (length), `$((1+2*3))` (integers, `+ - * / %`, comparisons), `$(cmd)` and backticks (fork, capture, strip trailing newlines), `$@`, `$*`, `$#`, `$?`, `$$`, `$!`, `$0`..`$9`:

<!-- run: ./zish -c 'unset v; echo ${v:-default} [${v}] ${#HOME} $((2+3*4)) $(echo nested $(echo twice)); set -- a "b c" d; echo $# "$@" | cat; for p in "$@"; do echo "<$p>"; done' -->
```console
$ ./zish -c 'unset v; echo ${v:-default} [${v}] ${#HOME} $((2+3*4)) $(echo nested $(echo twice)); set -- a "b c" d; echo $# "$@" | cat; for p in "$@"; do echo "<$p>"; done'
default [] 12 14 nested twice
3 a b c d
<a>
<b c>
<d>
```

The last loop prints `<b c>` as one item because `"$@"` is *one field per parameter*. (A first version printed an empty item for `"$@"` with no parameters at all; dash says "no field", which is why §22.10 exists.)

## 22.5 Executing a command

A simple command, after expansion, is a list of strings. If the first is a **builtin** (`cd`, `exit`, `export`, `echo`, `read`, ... §22.8) the shell runs it itself. Otherwise it forks, and the child:

1. puts the redirections in place (`dup2`),
2. builds the environment (the exported variables, plus any `NAME=value` that preceded the command),
3. searches `PATH` and calls `execve`.

The parent waits (`wait4`) and turns the answer into a status: the exit code, or 128 plus the number of the signal that killed the child. A command that cannot be found is 127, one that cannot be executed is 126. `strace` shows all of it for a two-stage pipeline (exercise 22.1 makes you count):

<!-- run: strace -f -e trace=fork,pipe2,dup2 -o /tmp/zish.trace ./zish -c 'echo hi | tr a-z A-Z > /dev/null'; for c in fork pipe2 dup2; do echo "$c: $(grep -c "^[0-9]* $c(" /tmp/zish.trace)"; done -->
```console
$ strace -f -e trace=fork,pipe2,dup2 -o /tmp/zish.trace ./zish -c 'echo hi | tr a-z A-Z > /dev/null'; for c in fork pipe2 dup2; do echo "$c: $(grep -c "^[0-9]* $c(" /tmp/zish.trace)"; done
fork: 2
pipe2: 1
dup2: 3
```

Two forks (one per stage), one `pipe2`, three `dup2` (the pipe's ends onto 1 and 0, then `/dev/null` onto 1). `echo` is a builtin, so only `tr` is executed. The PATH search is visible too: the shell tries each directory in order until `execve` stops answering `ENOENT`.

<!-- run: ./zish -c 'nosuchcommand; echo $?; ./data/a.txt; echo $?; sh -c "exit 9"; echo $?; sh -c "kill -9 \$\$"; echo $?' -->
```console
$ ./zish -c 'nosuchcommand; echo $?; ./data/a.txt; echo $?; sh -c "exit 9"; echo $?; sh -c "kill -9 \$\$"; echo $?'
127
126
9
137
zish: nosuchcommand: not found
zish: ./data/a.txt: Permission denied
```

### Redirections

A redirection `n>file` means: open the file, and make descriptor *n* refer to it (`dup2`). They are applied **in order**, which is why these differ:

<!-- run: ./zish -c 'ls nosuch >/dev/null 2>&1; echo "a: $?"; ls nosuch 2>&1 >/dev/null; echo "b: $?"' -->
```console
$ ./zish -c 'ls nosuch >/dev/null 2>&1; echo "a: $?"; ls nosuch 2>&1 >/dev/null; echo "b: $?"'
a: 2
ls: cannot access 'nosuch': No such file or directory
b: 2
```

(Both fail with status 2; what differs is where the message went. Run them without the `>/dev/null` parts to see.) A redirection on a *builtin* must not leave the shell's own descriptors changed, so the shell first saves each descriptor it is about to replace (`fcntl` `F_DUPFD_CLOEXEC` to a number of 10 or more), runs the builtin, then restores:

<!-- listing: src/shell.zig:425-436 -->
<!-- listing: src/shell.zig:425-436 -->
```zig
    pub fn applyRedirs(sh: *Shell, a: Allocator, redirs: []const parser.Redir, saved: *std.ArrayList([2]i32)) bool {
        for (redirs) |r| {
            const target = expand.expandSingle(sh, a, r.target) catch return false;
            const fd: i32 = r.fd;
            // save the old descriptor first (or note that it was closed)
            const keep: i32 = sys.saveFd(fd) orelse -1;
            saved.append(a, .{ fd, keep }) catch return false;
            switch (r.op) {
                .in, .out, .append => {
                    const z = a.dupeSentinel(u8, target, 0) catch return false;
                    const rc = sys.open(z, switch (r.op) {
                        .in => .read,
```

(The first lines of `applyRedirs`: expand the target, save the old descriptor, then open or duplicate.) A failed redirection makes the command fail with status 2, as in dash.

## 22.6 Pipelines

`a | b | c` creates two pipes and three processes **at once**: every stage runs concurrently, connected by kernel buffers. The loop in `runPipe` makes one pipe per boundary, forks, and in each child wires standard input and output before running the command:

<!-- listing: src/shell.zig:508-546 -->
<!-- listing: src/shell.zig:508-546 -->
```zig
    fn runPipe(sh: *Shell, a: Allocator, cmds: []*Node, text: []const u8) u8 {
        var pids: std.ArrayList(i32) = .empty;
        var pgid: i32 = 0;
        var prev_read: i32 = -1;
        for (cmds, 0..) |cmd, k| {
            const last = k == cmds.len - 1;
            var fds: [2]i32 = .{ -1, -1 };
            if (!last) fds = sys.pipe() catch {
                sys.err("zish: cannot create a pipe\n", .{});
                return 1;
            };
            const pid = sys.fork() catch {
                sys.err("zish: cannot fork\n", .{});
                return 1;
            };
            if (pid == 0) {
                sh.childSetup(pgid);
                if (prev_read >= 0) _ = sys.dup2(prev_read, 0);
                if (!last) _ = sys.dup2(fds[1], 1);
                if (prev_read >= 0) sys.close(prev_read);
                if (!last) {
                    sys.close(fds[0]);
                    sys.close(fds[1]);
                }
                sh.jobs = .empty;
                const st = sh.exec(a, cmd, true);
                sys.exit(st);
            }
            if (pgid == 0) pgid = pid;
            if (sh.interactive) sys.setpgid(pid, pgid);
            pids.append(a, pid) catch {};
            if (prev_read >= 0) sys.close(prev_read);
            if (!last) {
                sys.close(fds[1]);
                prev_read = fds[0];
            }
        }
        return sh.waitForeground(pids.items, pgid, text);
    }
```

Details worth the space:

- **Every stage is a forked child**, even a builtin and even the last one. `echo x | read v` therefore does *not* set `v` in the shell (a real, famous surprise) and `exit | true` does not exit the shell. (POSIX leaves the last stage unspecified; dash and zish fork it.)
- **The parent closes its copies** of the pipe ends. A reader sees end-of-file only when *every* write end is closed, so one forgotten descriptor hangs the pipeline.
- **The status** of a pipeline is the status of its last command (`false | true` is 0); `!` negates it. The bug build `first_status` of §22.10 breaks exactly this.
- **SIGPIPE** (Chapter 21): Zig installs a do-nothing handler, `execve` resets it, but a child that keeps running shell code would see `EPIPE` forever. `childSetup` restores the default:

<!-- listing: src/shell.zig:487-495 -->
<!-- listing: src/shell.zig:487-495 -->
```zig
    pub fn childSetup(sh: *Shell, pgid: i32) void {
        // Zig's start-up installs a do-nothing SIGPIPE handler (so a write fails with EPIPE). exec resets handlers, but a child that
        // keeps running shell code (a builtin, a loop in a pipeline stage) would see EPIPE forever instead of dying: restore the default.
        sys.setSignal(.PIPE, .default);
        if (sh.interactive) {
            for ([_]linux.SIG{ .INT, .QUIT, .TSTP, .TTIN, .TTOU }) |s| sys.setSignal(s, .default);
            sys.setpgid(0, pgid);
        }
    }
```

Exercise 22.4 removes that line and runs `while true; do echo y; done | head -n 1`: the loop, a builtin in a forked child, never ends.

<!-- run: ./zish -c 'false | true; echo "a: $?"; true | false; echo "b: $?"; ! false | false; echo "c: $?"; echo x | { read v; echo "got $v"; }; { echo 1; echo 2; } | wc -l | tr -d " "' -->
```console
$ ./zish -c 'false | true; echo "a: $?"; true | false; echo "b: $?"; ! false | false; echo "c: $?"; echo x | { read v; echo "got $v"; }; { echo 1; echo 2; } | wc -l | tr -d " "'
a: 0
b: 1
c: 0
got x
2
```

## 22.7 Job control

An interactive shell gives every pipeline its own **process group**, and tells the terminal which group is the **foreground** group (`tcsetpgrp`). Only the foreground group receives the keyboard's signals: `^C` becomes SIGINT, `^Z` SIGTSTP, for that group alone. The shell itself ignores those signals and `SIGTTOU`/`SIGTTIN`, and each child puts them back to their defaults (`childSetup`).

```text
   terminal (pty): foreground group = 4720        zish   pid 4711, group 4711
        |                                           +-- sleep 30   pid 4720, group 4720  (tcsetpgrp(0, 4720))
   ^C -> SIGINT to group 4720 only                  +-- sleep 99 & pid 4725, group 4725  (background group)
   ^Z -> SIGTSTP to group 4720; wait4(WUNTRACED) says "stopped"; the shell takes the terminal back
```

`waitForeground` gives the terminal to the job, waits with `WUNTRACED` (so a stop is reported as well as an exit), and takes the terminal back. A stopped job goes into the job table; `bg` and `fg` send it `SIGCONT` to its group. The following is a real session on a pseudo-terminal, driven by `jobtest.py`, which is also the test (process ids are replaced by `<pid>`):

<!-- run: python3 jobtest.py --show -->
```console
$ python3 jobtest.py --show
zish$ sleep 30 &
[1] <pid>
zish$ jobs
[1]+  Running  sleep 30 &
zish$ kill %1
zish$
[1]+  Exit 143  sleep 30
zish$ sleep 30
^Z
[1]+  Stopped  sleep 30
zish$ jobs
[1]+  Stopped  sleep 30
zish$ bg
[1]+ sleep 30 &
zish$ jobs
[1]+  Running  sleep 30 &
zish$ fg
sleep 30
^C
zish$ echo status=$?
status=130
zish$ echo shell-still-alive
shell-still-alive
zish$ exit
```

What to notice: the shell survives `^C` (status 130 = 128 + 2 for the interrupted `sleep`); `kill %1` is reported as `Exit 143` (128 + 15) at the *next prompt*. That last detail is a limitation, not a design: real shells use `SIGCHLD` to notice at once; `zish` polls for finished jobs before each prompt. A shell that is not interactive (a script, `-c`) has no job control: no terminal, no groups, no `^Z`. Background jobs still work (`&`, `wait`), with standard input from `/dev/null`.

## 22.8 Builtins

Most commands are programs. A command is a builtin when running it as a program would be pointless or impossible:

| Builtin | Why it cannot be a program |
|---|---|
| `cd`, `export`, `unset`, `shift`, `set --` | they change the shell's *own* state (directory, variables, parameters); a child's changes vanish with the child |
| `exit`, `break`, `continue`, `.`, `eval` | they control or re-enter the shell itself |
| `read` | it assigns variables |
| `jobs`, `fg`, `bg`, `wait`, `kill %n` | they use the shell's job table |
| `echo`, `true`, `false`, `:`, `pwd` | they could be programs; builtins are faster (no fork) |
| `command`, `exec` | they talk about how commands are found and started |

The classic demonstration: `cd` in a pipeline stage or a subshell is invisible afterwards.

<!-- run: ./zish -c 'cd data; (cd sub; echo "in the subshell: $(ls)"); echo "still in: $(pwd | sed "s|.*/||")"; cd / | cat; echo "after cd / in a pipeline: $(pwd | sed "s|.*/||")"' -->
```console
$ ./zish -c 'cd data; (cd sub; echo "in the subshell: $(ls)"); echo "still in: $(pwd | sed "s|.*/||")"; cd / | cat; echo "after cd / in a pipeline: $(pwd | sed "s|.*/||")"'
in the subshell: x.c
y.c
z.h
still in: data
after cd / in a pipeline: data
```

`echo` follows dash here: backslash sequences (`\n`, `\t`, `\c`, `\0NNN`) are interpreted, and only a first argument `-n` is an option.

## 22.9 Writing a shell is mostly deciding what to leave out

Not implemented, on purpose: functions, `case` (exercise 22.6), here-documents, `trap`, `set -e`/`-x`, aliases, history, line editing, `${x%pat}` forms (exercise 22.3), `$IFS` other than the default, `$(...)` inside arithmetic, `wait` for a job from another shell, notification of finished jobs between prompts, and the many `bash` additions. Each is a few dozen lines on top of this structure, and each is a place where a quick shell turns into a different language from the one scripts are written in.

## 22.10 Testing against dash

`difftest_sh.py` runs a script under `dash -c` and `zish -c` in fresh copies of a directory, and compares standard output and exit status (diagnostics are worded differently by every shell, so they are not compared). The cases cover quoting, every expansion form, globbing, lists, pipelines, redirections, `if`/`while`/`for`, builtins, background jobs, exit statuses and syntax errors; and there is a generator of random scripts built from the same pieces.

<!-- run: python3 -c "import difftest_sh; print(len(difftest_sh.CASES), 'fixed cases')" -->
```console
$ python3 -c "import difftest_sh; print(len(difftest_sh.CASES), 'fixed cases')"
254 fixed cases
```

<!-- run: python3 difftest_sh.py --random 300 --seed 7 -->
```console
$ python3 difftest_sh.py --random 300 --seed 7
554 cases, 0 differ
```

What the comparison taught me, in the order it found it (the first run had 7 differences in 254 cases):

- a backslash before a newline *inside a word* removes both (a line continuation); the lexer kept it;
- `echo .*` in dash lists `.` and `..` too: a pattern with a literal leading dot matches them;
- a failed redirection is status **2** in dash, not 1;
- `echo hi >&-` (a closed standard output) makes `echo` fail with status 1: a builtin must check that its write worked;
- a script without a `#!` line must be run by the shell itself when `execve` says `ENOEXEC`;
- `command -v` was missing;
- later, from the random generator and the `$@` case: `"$@"` with no parameters produces **no** field, not an empty one.

The random generator taught a different lesson, about the *test*: the first version found "differences" that were races. Pipeline stages run concurrently, so a stage that writes a file while another expands `*.txt`, or a stage killed by SIGPIPE before it writes, gives different output from run to run in *any* shell. The generator now writes redirections only in the last stage of a pipeline, to a file no glob matches.

### A test that cannot fail proves nothing

Two deliberately broken shells (`make broken`): one gives a pipeline the status of its *first* command, one leaves glob results in directory order. The same test must reject both.

<!-- run: for b in first_status unsorted_glob; do python3 difftest_sh.py --zish out/broken-$b/bin/zish-broken --random 200 --seed 2 --expect-fail | tail -1 | sed 's/[0-9]* differ/N differ/'; done -->
```console
$ for b in first_status unsorted_glob; do python3 difftest_sh.py --zish out/broken-$b/bin/zish-broken --random 200 --seed 2 --expect-fail | tail -1 | sed 's/[0-9]* differ/N differ/'; done
454 cases, N differ: the broken build was caught
454 cases, N differ: the broken build was caught
```

## Guided exercises

Solutions are in `book_003/exercises/solutions/ch22/` (spoilers); `check_ch22.py` re-derives every one.

**22.1 Count the system calls.** With `strace -f -e trace=fork,vfork,clone,execve,pipe2,dup2`, trace `zish -c 'echo hi | tr a-z A-Z > /dev/null'`. How many forks, pipes, `dup2` calls and `execve` calls, and why does `execve` appear several times for `tr`? (`check_ch22.py` states the numbers.)

**22.2 Twelve expansions.** Predict, then verify under dash and `zish`, the output of the twelve scripts in `ex2-answer.md`'s list (quoting, splitting, globbing, substitution, arithmetic).

**22.3 Prefix and suffix removal.** Add `${v#pat}`, `${v##pat}`, `${v%pat}` and `${v%%pat}` (remove the shortest or longest matching prefix or suffix; `fnmatch` is already in `expand.zig`). Check against dash. (`ex3/expand.zig`.)

**22.4 Remove the SIGPIPE reset.** Delete the `setSignal(.PIPE, .default)` lines, rebuild, and run `while true; do echo y; done | head -n 1`. Explain, and say why a *command* started by `exec` would not have the problem. (The script in `check_ch22.py` applies the edit.)

**22.5 Who owns the terminal?** On a pty, run `sleep 3` under an interactive `zish` and look at `ps -o pid,pgid,tpgid,stat` for the shell and the `sleep`. Which process group is the terminal's foreground group, and what does the `+` in the `STAT` column mean? (`ex5_tpgid.py`.)

## Independent challenge

**22.6 `case`.** Add `case WORD in pat|pat) list ;; ... esac`. Patterns use the same `fnmatch` as globbing (a quoted `*` is a literal star); the first matching item runs; the status is that of its last command, or 0 if nothing matched. This needs a new token (`;;`), a grammar rule, a tree node and a few lines of execution. Make the dash comparison first. (`challenge/apply_case.py` is the solution as edits to the chapter's sources; 19 cases pass.)

## Documentation exercise

**22.7** In the POSIX Shell Command Language, find what `"$@"` and `"$*"` expand to, in particular with no positional parameters, and verify by experiment under dash and `zish`. (`doc-answer.md`.)

## Summary

A shell is four small programs in a row (lexer, parser, expander, executor) plus a table of children. Quote removal is delayed so the expander can remember which bytes were quoted. Pipelines are concurrent processes joined by pipes, each forked, each with the signals restored. Job control is process groups and the terminal's foreground group. The way to know the result is right is to run the same scripts through a shell that is trusted, and to make sure the test can fail.

## What to carry forward

- Chapter 23 starts from the C library's view of everything this chapter did with raw system calls.
- Chapter 29 (debugging systems software) reuses `strace -f` on a process tree, as in §22.5.
- Project 2 (Chapter 32, a process supervisor) builds on Chapter 15's `zsup` and the signal handling of §22.7.
