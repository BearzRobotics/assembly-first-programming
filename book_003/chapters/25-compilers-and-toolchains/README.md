# Chapter 25 — Compilers and Toolchains

<!-- diagrams: 6 -->

**Prerequisites:** [Book 1, Chapter 24](../../../book_001/chapters/24-linking/README.md) (objects, symbols, the linker), [Book 2, Chapter 7](../../../book_002/chapters/07-recognizing-compiler-output/README.md) (what compilers produce) and [Book 2, Chapter 17](../../../book_002/chapters/17-linking-and-runtime-resolution/README.md) (relocation and resolution), [Chapter 3](../03-zig-for-systems-programming/README.md) and [Chapter 8](../08-executable-loading/README.md) of this book (Zig, and what happens when a program starts). Zig 0.17.1, Linux x86-64.

**By the end of this chapter you can:**
- Name the stages between source text and a running program, and say which program does each one.
- Write a small compiler: a lexer, a recursive-descent parser, a checker, an intermediate representation, an optimizer and an x86-64 code generator.
- Assemble and link its output by hand, and read the object file before and after linking to watch a relocation being resolved.
- Test a compiler against an independent model of the language, and show that the test can fail.
- Explain what a runtime is, why this one needs one line of assembly, and replace it without touching the compiler.
- Use Zig as a cross-compiling C toolchain, and say what `compiler-rt` and the build cache are.

## 25.1 What a toolchain is

A **toolchain** is the set of programs that turn what a person wrote into what a machine runs. Each one is small and does one job, and the output of one is the input of the next:

```text
  source text      tokens          tree            IR            assembly        object file       executable
  fib.tl  ------>  lexer  ------>  parser ------> lowering ---> code generator -> assembler ----> linker
          (zc)                                      + optimizer    (zc)           (llvm-mc)        (ld)
  |<------------------- the compiler: one program, Zig, written in this chapter ------------>|    |<- not ours ->|

  the runtime (rt.o: _start and zc_print) joins at the last step:   prog.o + rt.o  --ld-->  prog
```

In this chapter the compiler is ours (`zc`, about a thousand lines of Zig) and the assembler and linker are the ones you already know ([Book 1, Chapter 24](../../../book_001/chapters/24-linking/README.md)). Real compilers have more stages and more representations, but the shape is this one. The chapter's second half steps back to the tools themselves: archives, the linker's map, and the toolchain that comes inside the Zig compiler.

**Where C and assembly appear.** The compiler is pure Zig. Assembly appears twice, both times because nothing else can do it: the compiler's *output* is assembly (that is what a code generator emits), and the runtime's `_start` is five instructions of assembly, because before `_start` runs there is no stack frame and no function to call (see [Chapter 8](../08-executable-loading/README.md)). C appears in §25.11 only as the language `zig cc` compiles, to show the C toolchain inside Zig.

## 25.2 The language

Tiny has one type, the signed 64-bit integer. A program is a list of function definitions and statements; the statements outside any function are the `main` program.

<!-- listing: tl/fib.tl:1-11 -->
```text
// the smallest interesting program: recursion, a loop and a condition
fn fib(n) {
    if (n < 2) { return n; }
    return fib(n - 1) + fib(n - 2);
}

let i = 0;
while (i < 10) {
    print(fib(i));
    i = i + 1;
}
```

| Construct | Meaning |
|---|---|
| `let x = e;` / `x = e;` | declare and initialize, assign. Variables are local to a function and must be declared before use. |
| `print(e);` | write the integer and a newline |
| `if (c) { } else { }` / `while (c) { }` | a condition is true when it is not 0 |
| `fn f(a, b) { ... return e; }` | at most 6 parameters (the System V argument registers); falling off the end returns 0 |
| `+ - * / %` | wrap-around arithmetic; `/` and `%` truncate toward zero; dividing by 0 is a hardware fault (`SIGFPE`) |
| `< <= > >= == !=` | 1 or 0 |
| `&& \|\|` | short-circuit; the result is 1 or 0 |
| `-e` `!e` | negation; `!e` is 1 when `e` is 0 |

This is the specification the tests hold the compiler to. Two decisions are worth noticing. Arithmetic wraps instead of trapping, because that is what the machine's `add` does and a compiler that promised more would have to emit extra code. Division by zero is *not* defined: the language says so instead of inventing a behaviour (§25.10 shows how the random tests avoid it).

## 25.3 The lexer

The **lexer** turns characters into **tokens**: a number, a name, a keyword, a punctuation mark. It skips spaces and `//` comments and remembers the line number for error messages.

<!-- listing: src/front.zig:9-16 -->
```zig
    int, ident, kw_fn, kw_let, kw_if, kw_else, kw_while, kw_return, kw_print,
    lparen, rparen, lbrace, rbrace, comma, semi, assign,
    plus, minus, star, slash, percent, lt, le, gt, ge, eq, ne, andand, oror, bang, eof,
};

pub const Token = struct { tag: Tag, text: []const u8, line: u32 };

pub const LexError = error{ BadCharacter, IntegerTooLarge, OutOfMemory };
```

Running it on a one-line program:

<!-- run: printf 'let x = 40 + 2;\nprint(x);\n' > out/t.tl; ./zig-out/bin/zc --tokens out/t.tl -->
```console
$ printf 'let x = 40 + 2;\nprint(x);\n' > out/t.tl; ./zig-out/bin/zc --tokens out/t.tl
1: kw_let 'let'
1: ident 'x'
1: assign '='
1: int '40'
1: plus '+'
1: int '2'
1: semi ';'
2: kw_print 'print'
2: lparen '('
2: ident 'x'
2: rparen ')'
2: semi ';'
3: eof ''
```

Two-character operators (`<=`, `==`, `&&`) are tried before one-character ones; that is the whole trick of lexing C-like languages. A character that starts no token is an error, reported with its line:

<!-- run[1]: ./zig-out/bin/zc tl/bad_char.tl -->
```console
$ ./zig-out/bin/zc tl/bad_char.tl
zc: tl/bad_char.tl: line 1: unexpected character '@'
```

The same message mechanism handles a number that does not fit in 64 bits:

<!-- run[1]: ./zig-out/bin/zc tl/bad_big.tl -->
```console
$ ./zig-out/bin/zc tl/bad_big.tl
zc: tl/bad_big.tl: line 1: integer 99999999999999999999 does not fit in 64 bits
```

## 25.4 The parser

The **parser** turns the flat token list into a tree that shows how the expressions nest. A **recursive-descent** parser has one function per level of the grammar, loosest-binding first: `expr` handles `||`, calls `andExpr` for the operands, which calls `equality`, and so on down to `primary`. The call nesting *is* the precedence.

<!-- listing: src/front.zig:176-191 -->
```zig
    fn additive(p: *Parser) ParseError!*Expr {
        var l = try p.term();
        while (true) {
            const op: BinOp = switch (p.peek().tag) { .plus => .add, .minus => .sub, else => return l };
            _ = p.next();
            l = try p.make(.{ .bin = .{ .op = op, .l = l, .r = try p.term() } });
        }
    }
    fn term(p: *Parser) ParseError!*Expr {
        var l = try p.unary();
        while (true) {
            const op: BinOp = switch (p.peek().tag) { .star => .mul, .slash => .div, .percent => .mod, else => return l };
            _ = p.next();
            l = try p.make(.{ .bin = .{ .op = op, .l = l, .r = try p.unary() } });
        }
    }
```

```text
  +-----------+----------------------------------------------------------------------------+
  | function  | handles                                                                    |
  +-----------+----------------------------------------------------------------------------+
  | expr      | ||          loosest: the first function called                             |
  | andExpr   | &&                                                                         |
  | equality  | == !=                                                                      |
  | relation  | < <= > >=                                                                  |
  | additive  | + -         left to right: the `while` loop keeps building to the left    |
  | term      | * / %                                                                      |
  | unary     | - !         prefix: calls itself                                           |
  | primary   | numbers, names, calls, ( expr )   tightest: the last function called       |
  +-----------+----------------------------------------------------------------------------+
     each row calls the row below it for its operands: the nesting of the calls is the precedence
```

Because `additive` calls `term` for both of its operands, `2 * 3` is already one node when `1 + ...` sees it: multiplication binds tighter without any table of priorities. Seeing the tree for a line shows it:

<!-- run: printf 'print(1 + 2 * 3 - 4);\n' > out/t.tl; ./zig-out/bin/zc --ast out/t.tl -->
```console
$ printf 'print(1 + 2 * 3 - 4);\n' > out/t.tl; ./zig-out/bin/zc --ast out/t.tl
main
  print (sub (add 1 (mul 2 3)) 4)
```

```text
        print
          |
         sub              1 + 2*3 - 4  =  ((1 + (2*3)) - 4)
        /   \             left to right: the `while` loop in additive makes the
      add    4            earlier operator the LEFT child of the later one
     /   \
    1    mul
        /   \
       2     3
```

The syntax errors name the line and what the parser expected and found:

<!-- run[1]: ./zig-out/bin/zc tl/bad_syntax.tl -->
```console
$ ./zig-out/bin/zc tl/bad_syntax.tl
zc: tl/bad_syntax.tl: line 1: expected an expression, found ';'
```

## 25.5 The checker

A program can be well-formed and still meaningless: `print(y);` where `y` does not exist. The **checker** walks the tree and rejects what the grammar cannot see: an undeclared name, a call to a function that does not exist, the wrong number of arguments, a function defined twice, more than six parameters.

<!-- run[1]: ./zig-out/bin/zc tl/bad_undefined.tl -->
```console
$ ./zig-out/bin/zc tl/bad_undefined.tl
zc: tl/bad_undefined.tl: line 1: 'y' is not defined here
```

<!-- run[1]: ./zig-out/bin/zc tl/bad_arity.tl -->
```console
$ ./zig-out/bin/zc tl/bad_arity.tl
zc: tl/bad_arity.tl: line 2: 'f' takes 2 argument(s), not 1
```

Everything after the checker may assume that names resolve and arities match; that is what a checker is for. A compiler that skips it ends up with its code generator crashing on input the user typed.

## 25.6 The intermediate representation

Generating machine code straight from the tree works, but it ties the code generator to the shape of the language. Compilers instead *lower* the tree to an **intermediate representation** (IR), a small language with no nesting. `zc`'s IR is a **stack machine**: every instruction takes its operands from a stack and pushes its result.

| Instruction | Effect |
|---|---|
| `push N` / `load S` / `store S` | push a constant, push local slot S, pop into slot S |
| `add sub mul div mod lt le gt ge eq ne` | pop two, push the result |
| `neg` `not` `drop` | one operand |
| `call F N` | pop N arguments, push the result |
| `print` `ret` | pop and print, pop and return |
| `label` `jmp` `jz` `jnz` | control flow (`jz`: pop, jump if zero) |

Lowering an expression is a post-order walk: the operands, then the operator. Control flow becomes labels and jumps:

```text
   while (c) { body }                  if (c) { A } else { B }
   +---------------------------+       +---------------------------+
   | Ltop:                     |       |   <c>                     |
   |   <c>                     |       |   jz Lelse                |
   |   jz Lend      c false:   |       |   A                       |
   |   <body>       leave      |       |   jmp Lend                |
   |   jmp Ltop     go round   |       | Lelse:                    |
   | Lend:          again      |       |   B                       |
   +---------------------------+       | Lend:                     |
                                       +---------------------------+
```

For `&&` and `||` the same idea gives short-circuiting: `a && b` becomes "evaluate `a`; if zero jump to the place that pushes 0; evaluate `b`; ...". The IR of a program with a constant condition:

<!-- run: cat tl/fold.tl; echo ----; ./zig-out/bin/zc --ir tl/fold.tl -->
```console
$ cat tl/fold.tl; echo ----; ./zig-out/bin/zc --ir tl/fold.tl
let x = 2 * 3 + 4;
if (1 < 2) {
    print(x);
}
print(10 / 2 - 3);
----
func main params=0 slots=1
  push 2
  push 3
  mul
  push 4
  add
  store 0
  push 1
  push 2
  lt
  jz L0
  load 0
  print
L0:
  push 10
  push 2
  div
  push 3
  sub
  print
  push 0
  ret
```

## 25.7 The optimizer

An **optimizer** rewrites the IR into a faster or smaller IR that does the same thing. `zc -O` applies a handful of rules until none applies:

- **constant folding**: `push a; push b; op` becomes `push (a op b)` (division by zero is left for run time, because folding it would change the program's behaviour from "faults" to "compile error");
- `push a; neg` and `push a; not` fold; `push a; drop` disappears;
- **branch folding**: `push a; jz L` becomes a `jmp` or nothing, because the condition is known;
- `jmp L; label L` is a jump to the next instruction: delete it;
- **unreachable code**: nothing between a `jmp` or `ret` and the next label can run.

The listing of the first pass shows the style: look at what is in front of the cursor, rewrite, move on.

<!-- listing: src/ir.zig:180-192 -->
```zig
fn pass(code: []Inst) usize {
    var out: usize = 0;
    var i: usize = 0;
    while (i < code.len) {
        // push a; push b; bin op  ->  push (a op b)       (constant folding; division by zero is left to run time)
        if (i + 2 < code.len and code[i] == .push and code[i + 1] == .push and code[i + 2] == .bin) {
            if (evalBin(code[i + 2].bin, code[i].push, code[i + 1].push)) |v| {
                code[out] = .{ .push = v };
                out += 1;
                i += 3;
                continue;
            }
        }
```

The same program as in §25.6, optimized:

<!-- run: ./zig-out/bin/zc --ir -O tl/fold.tl -->
```console
$ ./zig-out/bin/zc --ir -O tl/fold.tl
func main params=0 slots=1
  push 10
  store 0
  load 0
  print
L0:
  push 2
  print
  push 0
  ret
```

The whole of `2 * 3 + 4` is now `push 10`, and the `if (1 < 2)` has vanished (its label stays: nothing in front of it was a jump, so nothing removed it, and a label costs nothing). Counting the instructions of the generated assembly (lines starting with four spaces and a letter), without and with `-O`:

<!-- run: for o in "" -O; do ./zig-out/bin/zc $o tl/fold.tl | grep -c '^    [a-z]'; done -->
```console
$ for o in "" -O; do ./zig-out/bin/zc $o tl/fold.tl | grep -c '^    [a-z]'; done
53
21
```

<!-- expect: ./zig-out/bin/zc tl/fold.tl | grep -c '^    [a-z]' => 53 -->
<!-- expect: ./zig-out/bin/zc -O tl/fold.tl | grep -c '^    [a-z]' => 21 -->
That is 53 instructions down to 21. On `fib.tl`, which has almost nothing to fold, the gain is small:

<!-- run: for o in "" -O; do ./zig-out/bin/zc $o tl/fib.tl | grep -c '^    [a-z]'; done -->
```console
$ for o in "" -O; do ./zig-out/bin/zc $o tl/fib.tl | grep -c '^    [a-z]'; done
85
81
```

An optimizer's value depends entirely on the program. A real one (LLVM has hundreds of passes) works on a register-based IR in SSA form so that it can see what a value *is* instead of where it sits on a stack; this chapter's stack IR is chosen for how short it is to write, and it says so by what it cannot do (it does not know that `load 0; load 0; add` could be a shift, or that a slot is never read).

## 25.8 Code generation

The **code generator** turns each IR instruction into machine instructions. `zc` uses the simplest scheme there is: the IR's stack *is* the machine stack. `push` is `push`, a binary operator pops its operands into registers, computes, and pushes the result:

<!-- listing: src/x64.zig:28-46 -->
```zig
        .bin => |op| {
            try out.appendSlice(gpa, "    pop rcx\n    pop rax\n");
            switch (op) {
                .add => try out.appendSlice(gpa, "    add rax, rcx\n"),
                // build option `bug_swap_sub`: the deliberately wrong compiler of the chapter's control experiment
                .sub => try out.appendSlice(gpa, if (build_options.bug_swap_sub) "    sub rcx, rax\n    mov rax, rcx\n" else "    sub rax, rcx\n"),
                .mul => try out.appendSlice(gpa, "    imul rax, rcx\n"),
                .div => try out.appendSlice(gpa, "    cqo\n    idiv rcx\n"),
                .mod => try out.appendSlice(gpa, "    cqo\n    idiv rcx\n    mov rax, rdx\n"),
                .lt, .le, .gt, .ge, .eq, .ne => {
                    const cc = switch (op) {
                        .lt => "l", .le => "le", .gt => "g", .ge => "ge", .eq => "e", .ne => "ne",
                        else => unreachable,
                    };
                    try out.print(gpa, "    cmp rax, rcx\n    set{s} al\n    movzx eax, al\n", .{cc});
                },
            }
            try out.appendSlice(gpa, "    push rax\n");
        },
```

Every function gets a **frame**: `rbp` points at a fixed spot, the local variable slots live at negative offsets from it, and the temporary values of the stack machine pile up below them.

```text
  high addresses
  +--------------------+
  | return address     |   <- pushed by `call`
  | saved rbp          |   <- push rbp; mov rbp, rsp      rbp points here
  | slot 0  (param a)  |   rbp-8     parameters arrive in rdi, rsi, ... and are stored here
  | slot 1  (param b)  |   rbp-16
  | slot 2  (local t)  |   rbp-24    `sub rsp, 8*nslots` reserved the slots
  +--------------------+
  | temporaries        |   the stack machine's stack: push / pop live here
  | ...                |   <- rsp
  low addresses
```

Tiny's functions follow the System V calling convention (arguments in `rdi, rsi, rdx, rcx, r8, r9`, result in `rax`), for a reason that is the point of conventions: the runtime is Zig code and it has to be callable from the compiler's output, and the other way round. The generated code for `fib` begins like this:

<!-- run: ./zig-out/bin/zc tl/fib.tl | sed -n '1,30p' -->
```console
$ ./zig-out/bin/zc tl/fib.tl | sed -n '1,30p'
    .intel_syntax noprefix
    .text
    .globl f_fib
f_fib:
    push rbp
    mov rbp, rsp
    sub rsp, 8
    mov [rbp-8], rdi
    push qword ptr [rbp-8]
    push 2
    pop rcx
    pop rax
    cmp rax, rcx
    setl al
    movzx eax, al
    push rax
    pop rax
    test rax, rax
    jz .Lfib_0
    push qword ptr [rbp-8]
    pop rax
    leave
    ret
.Lfib_0:
    push qword ptr [rbp-8]
    push 1
    pop rcx
    pop rax
    sub rax, rcx
    push rax
```

(The pushes and pops in sequence look wasteful, and they are: `push rax; pop rax` does nothing. A peephole pass in the code generator, or a register allocator, would remove them. Compilers spend most of their effort exactly here.)

The one place the generated code takes care is `print`: it calls the runtime, which is Zig code compiled for the System V convention and may use instructions that need an aligned stack, so the call site rounds `rsp` down to a multiple of 16 and restores it afterwards (`r12` is callee-saved, so the runtime keeps it).

## 25.9 Assembling and linking by hand

`zc` stops at assembly text. Getting from there to a program is the job of two tools you already have, run by `zcc.sh`:

<!-- listing: zcc.sh:8-12 -->
```sh
trap 'rm -rf "$work"' EXIT
"$here/zig-out/bin/${ZC:-zc}" $ZCFLAGS "$src" > "$work/prog.s"                      # 1. Tiny -> assembly text
llvm-mc -filetype=obj -triple=x86_64-linux-gnu "$work/prog.s" -o "$work/prog.o"    # 2. assembly -> object file
ld -o "$out" "$work/prog.o" "$here/zig-out/lib/rt.o"                               # 3. objects -> executable
```

<!-- run: ./zcc.sh tl/fib.tl out/fib && ./out/fib | tr '\n' ' ' -->
```console
$ ./zcc.sh tl/fib.tl out/fib && ./out/fib | tr '\n' ' '
0 1 1 2 3 5 8 13 21 34
```

Ten Fibonacci numbers. To see what the linker does, take the smallest program, `print(7);`, and look at the object file *before* it is linked. It defines `zc_main` and refers to `zc_print`, which lives in another object:

<!-- run: printf 'print(7);\n' > out/one.tl; ./zig-out/bin/zc out/one.tl > out/one.s; llvm-mc -filetype=obj -triple=x86_64-linux-gnu out/one.s -o out/one.o; nm out/one.o -->
```console
$ printf 'print(7);\n' > out/one.tl; ./zig-out/bin/zc out/one.tl > out/one.s; llvm-mc -filetype=obj -triple=x86_64-linux-gnu out/one.s -o out/one.o; nm out/one.o
0000000000000000 T zc_main
                 U zc_print
```

`T` is "defined in the text section", `U` is "undefined: someone else must provide it". The call instruction is there, but its target is four zero bytes, with a **relocation** record next to it:

<!-- run: objdump -d -r -M intel out/one.o | grep -A1 'call' -->
```console
$ objdump -d -r -M intel out/one.o | grep -A1 'call'
   e:	e8 00 00 00 00       	call   13 <zc_main+0x13>
			f: R_X86_64_PLT32	zc_print-0x4
```

The assembler cannot know where `zc_print` will end up, so it writes `e8 00 00 00 00` and a note for the linker: "at offset `f`, put the distance to `zc_print`, minus 4 (the instruction's own end)". Linking resolves it:

<!-- run: ld -o out/one out/one.o zig-out/lib/rt.o && objdump -d -M intel out/one | grep -E 'call|^[0-9a-f]+ <' -->
```console
$ ld -o out/one out/one.o zig-out/lib/rt.o && objdump -d -M intel out/one | grep -E 'call|^[0-9a-f]+ <'
0000000000401000 <zc_main>:
  40100e:	e8 09 00 00 00       	call   40101c <zc_print>
000000000040101c <zc_print>:
  401099:	0f 05                	syscall
000000000040109d <_start>:
  4010a3:	e8 58 ff ff ff       	call   401000 <zc_main>
  4010af:	0f 05                	syscall
```

```text
   object file (before)                    |   executable (after)
   zc_main: ... e8 00 00 00 00  call ???   |   0x401000 zc_main: ... e8 09 00 00 00  call 0x40101c
                 ^^^^^^^^^^^^              |                           ^^^^^^^^^^^^
      R_X86_64_PLT32 zc_print-4            |   next instruction = 0x401013
      (the target is not known yet)        |   0x40101c - 0x401013 = 9   the displacement
```

The linker also placed the two objects one after the other (`zc_main` at `0x401000`, `zc_print` right behind it) and chose the entry point, which is where the kernel will jump (Chapter 8). It is `_start` in the runtime:

<!-- run: readelf -h out/one | grep -E 'Type|Entry point' -->
```console
$ readelf -h out/one | grep -E 'Type|Entry point'
  Type:                              EXEC (Executable file)
  Entry point address:               0x40109d
```

**Archives.** Runtimes are shipped as `.a` files: an archive is just a bag of object files with an index of the symbols each defines. The linker takes a member only when it satisfies a symbol that is undefined at that moment. Put the runtime and an object nobody needs into one archive and link:

<!-- run: cd toolchain && ./archive.sh -->
```console
$ cd toolchain && ./archive.sh
== ar t
rt.o
junk.o
== the linker map: which members were pulled in
Archive member included to satisfy reference by file (symbol)
../out/archive/libtl.a(rt.o)  ../out/archive/one.o (zc_print)
== is never_used in the executable?
0
```

`never_used` is not in the executable, and the linker's map file (`-Map`) says which member was included and which symbol asked for it. Order on the command line matters: the archive is searched when the linker reaches it, for what is undefined *so far* (Exercise 5 tries it).

## 25.10 Testing a compiler

A compiler is a program whose input is a program, so it has more ways to be wrong than most. Hand-written examples catch the mistakes you thought of. The more powerful test is **differential**: generate many programs, run each through the compiler *and* through something else that is known to be right, and compare.

`gen_prog.py` does both halves. It builds a random Tiny program as Python data, prints it as Tiny source, and *evaluates it itself*, with the rules of §25.2 (wrap-around, truncating division, short-circuiting). The evaluator shares no code with `zc`: when they disagree, one of them is wrong. A program from the generator:

<!-- run: python3 gen_prog.py 7 | head -12 -->
```console
$ python3 gen_prog.py 7 | head -12
fn f0() {
    let v0 = ((3 + 11969) && (5 >= 18519));
    let v1 = (((8 + v0) + v0) + (2 + (-v0)));
    let v2 = ((!(-v0)) - ((v0 / ((v0 * v0) + 1)) + (v1 && v1)));
    return ((v0 - v0) <= (v1 - v1));
}
fn f1() {
    let v3 = (((95094 + 30935) - (9223372036854775807 - 98591)) / ((((4611686018427400249 + 17) >= (-1099511627783)) * ((4611686018427400249 + 17) >= (-1099511627783))) + 1));
    print((!(v3 % ((v3 * v3) + 1))));
    return ((27867 || v3) * f0());
}
let v4 = 55312;
```

The generator avoids what the language leaves undefined: a divisor is always `d*d + 1`, which wrapped around 2^64 is never 0 and never -1, so no generated program faults. The test compiles every program twice, plain and with `-O`, and requires the output of both to match the model:

<!-- run: python3 fuzz_zc.py 100 -->
```console
$ python3 fuzz_zc.py 100
200 compilations of 100 programs, 0 wrong
```

Does that test notice a wrong compiler? Build one on purpose: `zig build -Dbug_swap_sub=true` produces `zc-buggy`, which emits `a - b` as `b - a` (the build option is the only difference, see `build.zig`). The same test, pointed at it, must fail:

<!-- run: python3 fuzz_zc.py 50 --control | tail -1 -->
```console
$ python3 fuzz_zc.py 50 --control | tail -1
100 compilations of 50 programs, 58 wrong
```

The control exits successfully only because the test found wrong results. A test that has never been seen to fail has not been shown to test anything.

## 25.11 Zig's own toolchain

Zig contains a complete C and C++ compiler (the LLVM `clang` front end, built into the `zig` binary) and a linker. That makes Zig useful even to people who never write Zig:

<!-- run: zig cc --version | head -1 -->
```console
$ zig cc --version | head -1
clang version 22.1.8
```

**Cross-compiling.** The same C file, built for five targets by changing one flag. There is no cross-compiler to install and no sysroot to assemble: Zig builds the C library it needs (musl, or glibc stubs) for the target on first use and caches it.

<!-- listing: toolchain/h.c -->
```c
#include <stdio.h>

int main(void) {
    puts("hello from zig cc");
    return 0;
}
```

<!-- run: cd toolchain && ./cross.sh -->
```console
$ cd toolchain && ./cross.sh
x86_64-linux-musl        ELF 64-bit LSB executable, x86-64
aarch64-linux-musl       ELF 64-bit LSB executable, ARM aarch64
riscv64-linux-musl       ELF 64-bit LSB executable, UCB RISC-V
arm-linux-musleabihf     ELF 32-bit LSB executable, ARM
x86_64-windows-gnu       PE32+ executable for MS Windows 6.00 (console), x86-64
hello from zig cc
```

Only the first one was run; the others are the right *kind* of file for their machines, which is what the `file` command can check. (Running them needs an emulator or the machine: QEMU user-mode is the usual way, and it is not installed here, so the chapter does not claim they work.)

**glibc versions.** Programs linked against a newer glibc than the target machine has fail with `version GLIBC_2.xx not found`. `zig cc` lets the target name a glibc version, and then offers only what that version had:

<!-- run: cd toolchain && ./glibc.sh -->
```console
$ cd toolchain && ./glibc.sh
== -target x86_64-linux-gnu.2.17
error: call to undeclared function 'getrandom'; ISO C99 and later do not support implicit function declarations [-Wimplicit-function-declaration]
== -target x86_64-linux-gnu.2.28
GLIBC_2.2.5 GLIBC_2.25 GLIBC_2.4
```

With `gnu.2.17` the header of that release does not declare `getrandom` (it appeared in glibc 2.25), so the compiler says so; with `gnu.2.28` the program builds and its dynamic symbols carry version tags up to `GLIBC_2.25`.

**compiler-rt.** Some operations have no instruction on some machines: x86-64 cannot divide 128-bit integers. The compiler then emits a call to a helper, and the helpers live in a library that comes with the compiler, `compiler-rt`:

<!-- listing: toolchain/d.zig -->
```zig
// a 128-bit division: x86-64 has no instruction for it, so the compiler calls a helper from compiler-rt
export fn div128(a: u128, b: u128) u128 {
    return a / b;
}
```

<!-- run: cd toolchain && ./rt.sh -->
```console
$ cd toolchain && ./rt.sh
== in the object d.o
0000000000000000 T div128
                 U __udivti3
== in the executable
t compiler_rt.udivmod.__udivti3
T div128
t __udivti3
```

The object needs `__udivti3` (`U`, undefined); the linker found it in `compiler-rt`, which Zig builds for the target and adds, so the executable contains it (`t`, a local text symbol). Chapter 20 hit the same library from the other side: on AVR it failed to build, and the chapter turned it off.

**The cache.** Everything above is slow the first time and fast after, because Zig keys every compilation by a hash of its inputs (source, flags, target, compiler version) and stores results under `.zig-cache` and a global cache directory. A second `zig build` has nothing to do (the times and memory figures Zig prints are removed here, because they differ from run to run):

<!-- run: zig build --summary all 2>&1 | sed 's/ [0-9]*ms MaxRSS:[0-9]*M//' | head -6 -->
```console
$ zig build --summary all 2>&1 | sed 's/ [0-9]*ms MaxRSS:[0-9]*M//' | head -6
Build Summary: 6/6 steps succeeded
install success
+- install zc cached
|  +- compile exe zc safe native cached
|     +- options cached
+- install generated to lib/rt.o cached
```

The `cached` marks are the point: the compiler is a pure function from inputs to outputs, so it need not run again for the same inputs. (`zig build` is also the only build tool this book uses for Zig; for C it can drive `zig cc` the same way.)

## 25.12 Exercises

**Guided exercises** (solutions in [`exercises/solutions/ch25`](../../exercises/solutions/ch25/); `check_ch25.py` re-runs them):

1. **Precedence by hand.** Without running `zc`, write the tree for `print(1 + 2 * 3 - 4 < 5 && !0);` in the notation of `--ast`, then check it.
2. **What does `-O` remove?** Count the instructions of `tl/fold.tl` and `tl/fib.tl` with and without `-O` (§25.7), and explain *what* was removed in each case.
3. **Write a Tiny program.** Euclid's algorithm as a function `gcd(a, b)`; print `gcd(1071, 462)`, `gcd(17, 5)` and `gcd(0, 9)`. Compile and run it with `zcc.sh`.
4. **One relocation, by hand.** For `print(7);` find the relocation in the object file and the instruction's address after linking; compute the displacement that the linker stored and check it against the bytes.
5. **Archive order.** Does `ld -o x libtl.a one.o` link, with the archive first? Predict, test, then find out why with `-Map`. Change the entry symbol (`-e zc_main`) and test both orders again.
6. **One source, several machines.** Build `toolchain/h.c` for `riscv64-linux-musl`, `aarch64-linux-musl` and `x86_64-windows-gnu`, and read each file's header with `readelf -h` or `llvm-readobj --file-headers` instead of `file`.

**Independent challenge.** Write a second runtime, `rt_hex.zig`, whose `zc_print` writes numbers in hexadecimal (`255` as `0xff`, `-1` as `0xffffffffffffffff`). Link `zc`'s unchanged output with it. Why does the compiler not need to change?

**Documentation exercise.** The GNU ld manual (`--gc-sections`; [the cached copy](../../../reference/manuals/gnu/ld.pdf)) says unused sections are removed, and advises compiling with `-ffunction-sections`. Verify both statements with a C file of two functions, one unused, and `nm`.

## Summary

- A toolchain is a pipeline of small programs. `zc` does the first half (lexer, parser, checker, IR, optimizer, code generator); `llvm-mc` and `ld` the second.
- A recursive-descent parser has one function per precedence level; the order of the calls is the precedence.
- An IR separates *what the program means* from *what the machine has*; an optimizer is a set of rewrite rules applied until none fits.
- The relocation is the whole job of the linker in one line: the assembler leaves a hole and a note; the linker fills the hole.
- Archives are searched once, in order, for symbols undefined at that moment.
- A compiler is tested by comparing it with an independent model on random programs, and the test is trusted only after it has been seen to fail on a deliberately wrong compiler.
- Zig bundles a cross-compiling C toolchain, a pinned glibc selector, `compiler-rt` and a content-addressed cache.

## What to carry forward

- [Chapter 26](../26-systems-security/README.md) uses `zig cc` to compare protections that C compilers add and Zig does not, and the build flags that turn them on.
- Project 6 (a reusable component) packages a library for other projects: the object/archive/link view of this chapter is what its users will see.
- What this compiler does not do: types, register allocation, real optimization, debug information, error recovery after the first error. Each is a book of its own; the tools of [Book 2](../../../book_002/chapters/07-recognizing-compiler-output/README.md) show what production compilers produce.
