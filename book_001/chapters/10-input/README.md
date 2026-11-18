# Chapter 10 — Interactive Input and Validation

**Prerequisites:** Chapters 6, 8, and 9 (the main loop, text and numbers, functions and the calling convention).

**By the end of this chapter you can:**
- Read one line of input safely into a fixed-size buffer.
- Convert typed text to a number, and report *why* a conversion failed.
- Validate in layers (is it a number? is it in range? is it a sensible value?) and re-ask until it is right.
- Explain why input is the most dangerous thing a program handles, and what a buffer overflow is.
- Share code between programs with `.include`, and write repeatable tests for an interactive program.
- Complete OSE **Checkpoint B**: an interactive menu, ability modifiers, and validated editing.

## 10.1 Never trust input

Until now every number in our programs was typed into the source. A real program reads values from a person (or a file, or the network), and people make mistakes, press Enter too early, paste a novel, or send input meant to break things. A program that has only ever been tried with good input has not been tried.

Three habits run through this chapter:

1. **Know the limits.** Every buffer has a size. Every read must be told that size.
2. **Validate, then commit.** Check the input completely before changing any of the program's state.
3. **Say what was wrong.** "Invalid input" helps nobody. "Please enter a number from 3 to 18" does.

## 10.2 Reading a line

When you type on a terminal, nothing reaches your program until you press Enter. The terminal is in *canonical mode*: it collects the keystrokes (letting you correct mistakes with Backspace) and hands your program a whole line at once. Files and pipes have no such rule; a single `read` can return many lines or half of one.

> **Look it up.** [termios(3)](https://man7.org/linux/man-pages/man3/termios.3.html), section *Canonical and noncanonical mode* (`man 3 termios`): "Input is made available line by line." And `man 2 read` ([read(2)](https://man7.org/linux/man-pages/man2/read.2.html)): `read` may return fewer bytes than requested.

To behave the same everywhere, our `read_line` reads **one byte at a time** until it sees the newline (Chapter 6's approach, now as a proper function). Its contract is written above it in [`projects/ose-character-manager/lib/io.inc`](../../projects/ose-character-manager/lib/io.inc):

```text
read_line(rdi = buffer, rsi = capacity) -> rax = bytes stored, or -1 at end of input
                                           edx = 1 if the line was longer than the capacity
```

| What happened | `rax` | `edx` |
|---|---|---|
| A normal line | its length (newline **not** included) | 0 |
| An empty line (just Enter) | 0 | 0 |
| A line longer than `capacity` | `capacity` (the rest is read and thrown away) | 1 |
| End of input, nothing read | -1 | 0 |
| End of input after some text, no final newline | the text's length | 0 |

Notice what the function does **not** do: it never writes more than `capacity` bytes, and it does not add a zero terminator, because the length is returned. This is the "pointer plus length" convention from Chapter 8.

It returns *two* values, `rax` and `edx`. The System V ABI allows this: `rax` is the first return register and `rdx` the second (Chapter 9, Figure 3.4 in the psABI). Compilers use that for functions that return two 64-bit values.

You can *see* this from outside with `strace` (Chapter 2 §2.8). Here is the Checkpoint C program receiving the two input lines `q` and Enter; each byte is its own `read`:

```console
$ printf 'q\n' | strace -e trace=read ./character
read(0, "q", 1)                         = 1
read(0, "\n", 1)                        = 1
+++ exited with 0 +++
```

(Appendix E §E.6 lists the options; `-e trace=read` limits the output to `read` calls.)

File: [`readline.asm`](readline.asm) asks for a name with a 16-byte buffer:

<!-- expect: printf 'Mira\n' | ./readline => Name: Hello, Mira! -->
<!-- expect: printf 'Bartholomew the Magnificent\n' | ./readline => Name: Hello, Bartholomew the ! -->
<!-- expect: printf 'Bartholomew the Magnificent\n' | ./readline => (your name was longer than 16 characters, so it was cut) -->
```console
$ printf 'Mira\n' | ./readline
Name: Hello, Mira!
$ printf 'Bartholomew the Magnificent\n' | ./readline
Name: Hello, Bartholomew the !
(your name was longer than 16 characters, so it was cut)
```

## 10.3 Sharing code: `.include`

> **Cheat sheet.** Appendix B §B.8 (directives: `.include`, `.macro`, and the rest).

The helpers from Chapter 9 (`write_buf`, `write_num`, …) are now needed in several programs. Pasting them into each file would mean fixing every bug many times. Until Chapter 24 teaches real linking, we use **textual inclusion**: `.include "io.inc"` makes the assembler paste the file at that point. The Makefile tells `llvm-mc` where to look: `llvm-mc -I ../../projects/ose-character-manager/lib/ …`.

> **Look it up.** [Include](https://sourceware.org/binutils/docs/as/Include.html) in the GNU assembler manual, and `llvm-mc --help` for the `-I` include-path option.

`io.inc` also defines two small macros so that programs stay readable:

```gas
defstr ask, "Name: "     # defines  ask  (the bytes)  and  ask_len  (their count)
say ask                  # prints it:  mov rdi, offset ask / mov esi, offset ask_len / call write_buf
```

`defstr` takes everything after the first comma as the text (a `:vararg` parameter, [Macro](https://sourceware.org/binutils/docs/as/Macro.html)). Special bytes are written as escapes inside the string: `defstr menu, "\n1) Show\n"` has a newline (`\n`, byte 10) before and after the text.

## 10.4 Text to number: `parse_uint`

Chapter 8 turned a number into text by dividing by 10. Going back is the reverse: for each digit character, multiply the value so far by 10 and add the digit.

```text
"407":  0 → 0×10+4 = 4 → 4×10+0 = 40 → 40×10+7 = 407
```

<!-- listing: ../../projects/ose-character-manager/lib/io_functions.inc:194-203 -->
```gas
    mov   r8d, 0xFFFFFFFF           # the largest value we accept
.Lparse_uint_next:
    movzx edx, byte ptr [rdi + rcx]
    sub   edx, '0'                  # digit value, or a huge number if below '0'
    cmp   edx, 9
    ja    .Lparse_uint_not_digit    # unsigned compare catches < '0' and > '9'
    imul  rax, rax, 10
    add   rax, rdx
    cmp   rax, r8
    ja    .Lparse_uint_too_big      # checked at every digit, so rax never overflows 64 bits
```

The `sub`/`cmp`/`ja` pair is the one-compare range check from Chapter 7. Checking against the limit **after every digit**, not just at the end, matters: a 30-digit number would otherwise overflow the register silently and might wrap around to a small, valid-looking value. (That is exactly the bug in Chapter 3, with typed input as the cause.)

The function reports *what went wrong*, not just that something did:

| `edx` | Meaning |
|---|---|
| 0 | OK: the number is in `rax` |
| 1 | empty |
| 2 | a character that is not a digit |
| 3 | too large (> 4294967295) |

This is how error handling looks at the machine level: a status code returned in a register, and the caller must check it. (Rust's `"12x".parse::<u32>()` returns a `Result`; Python's `int("12x")` raises `ValueError`. Both are the same idea with the checking built into the language.)

In the debugger, break just after the call and look at the result registers (`p/d $rax`, `p/d $edx`). `number.asm` has a label `after_parse:` right after the call for this purpose: `breakpoint set -n after_parse` in LLDB, `break after_parse` in GDB. (Why a label, and not a line number? `llvm-mc -g` records line numbers for the *main* file only, so lines that come from an `.include`d file are filed under the including file's name, and `number.asm:35` would land inside `write_z`. A label is unambiguous.)

```text
input '42'           rax=42  edx=0
input '007'          rax=7   edx=0     leading zeros are accepted
input '12x'          rax=0   edx=2
input '4294967296'   rax=0   edx=3     one more than the largest 32-bit value
input ''             rax=0   edx=1
```

File: [`number.asm`](number.asm). I also ran `-5` and ` 7` (a leading space): both are rejected with status 2, since `parse_uint` accepts only the characters 0–9. A 23-digit number gets status 3. That strictness is a design choice; the exercises relax it.

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2: *IMUL—Signed Multiply* (the three-operand form `imul rax, rax, 10`).

### Other bases: decimal and hexadecimal

Chapter 3 gave you the formulas for moving between bases on paper. You now have everything needed to make the computer do it. Both directions are the two loops you already wrote, with **16 in place of 10**:

| Direction | Formula (base *B*) | Decimal code you have | Hex version |
|---|---|---|---|
| text → value | `value = value × B + digit`, character by character, left to right | `parse_uint`: `imul rax, rax, 10` / `add rax, rdx` | `shl rax, 4` / `or rax, digit` |
| value → text | divide by *B*; the **remainders, last first,** are the digits | `write_num`: `div ecx` (ecx = 10) | `and edx, 0xF` / `shr eax, 4` |

For hex the multiply and divide turn into shifts and masks, because 16 is a power of two: `× 16` is "shift left 4 bits", `÷ 16` is "shift right 4 bits", and `mod 16` ("the remainder") is "AND with 15", which keeps the low four bits. Each hex digit is exactly four bits (Chapter 3), so no arithmetic is really needed; the CPU just moves bits. Two details are new:

- **A digit is not always `'0'` plus the value.** Values 10 to 15 are the letters `a` to `f`. When converting *to* text, look the character up in a table, `hexdigits: .ascii "0123456789abcdef"` (Chapter 7's lookup table). When converting *from* text, a character is a digit if it is `'0'`–`'9'` or `'a'`–`'f'` in either case. Setting bit 5 (`or edx, 0x20`) turns `A`–`F` into `a`–`f`, the trick from Chapter 8, so one range check covers both.
- **How many digits fit?** Eight hex digits fill 32 bits. The check against 4294967295 that `parse_uint` did at every digit becomes a simple rule: more than eight characters is too big. (Leading zeros count in this simple version.)

File: [`convert.asm`](convert.asm). It reads a line, and chooses the direction by looking at it: a number starting with `0x` is read as hex and printed in decimal; any other number is read as decimal and printed in hex.

```gas
parse_hex:
    ...
.Lparse_hex_next:
    movzx edx, byte ptr [rdi + rcx]
    lea   r8d, [rdx - '0']          # r8d = digit value if the character was '0'..'9'
    cmp   r8d, 9
    jbe   .Lparse_hex_have          # unsigned compare: below '0' becomes a huge number
    or    edx, 0x20                 # fold 'A'..'F' to 'a'..'f'
    sub   edx, 'a'
    cmp   edx, 5
    ja    .Lparse_hex_not_digit     # not 'a'..'f' either
    lea   r8d, [rdx + 10]           # 'a' is the value 10
.Lparse_hex_have:
    shl   rax, 4                    # make room: one hex digit is four bits
    or    rax, r8                   # put the digit in the four empty bits
    ...
write_hex:
    ...
.Lwrite_hex_digit:
    mov   edx, eax
    and   edx, 0xF                  # the lowest hex digit: 0..15
    mov   dl, [rcx + rdx]           # look up its character
    dec   rsi
    mov   [rsi], dl
    shr   eax, 4                    # drop that digit
    jnz   .Lwrite_hex_digit
```

Trace `0x1ED` by hand: the value starts at 0; `1` gives `0x1`; shifting left 4 gives `0x10` and `E` (14) gives `0x1E`; shifting again gives `0x1E0` and `D` (13) gives `0x1ED` = 493. Going back, `0x1ED AND 0xF` = 13 → `d`, `>> 4` leaves `0x1E`; `AND 0xF` = 14 → `e`, `>> 4` leaves `1`; `1` → `1`. The digits come out last first, so the buffer is filled from its end, exactly as in Chapter 8's `itoa`.

<!-- run: printf '493\n0x1ED\n255\n0xff\n4294967296\n0xg1\n' | ./convert -->
```console
$ make && printf '493\n0x1ED\n255\n0xff\n4294967296\n0xg1\n' | ./convert
Number (decimal, or hex with 0x):   = 0x1ed
Number (decimal, or hex with 0x):   = 493
Number (decimal, or hex with 0x):   = 0xff
Number (decimal, or hex with 0x):   = 255
Number (decimal, or hex with 0x):   error: does not fit in 32 bits
Number (decimal, or hex with 0x):   error: not a digit in that base
Number (decimal, or hex with 0x): 
```

The last prompt is the program asking again; the input has ended, so it stops there.

I checked it against Python on 624 values (each of 312 numbers in both directions, including 0, 255, 65535, and 4294967295; upper- and lowercase input): no mismatches. `make test` repeats a short version.

## 10.5 Validate in layers

"Is this a valid score?" is really three questions:

1. **Syntax:** is it a whole number at all? (`parse_uint`'s job)
2. **Range:** is it between 3 and 18? (a comparison)
3. **Meaning:** is it something the program can accept? (for a name: not empty, not too long, plain ASCII; a score can't be anything else)

`ask_number(prompt, prompt length, min, max)` in the Checkpoint B source asks until all of the above hold, and prints a message that says which layer failed:

```text
Ability (1=STR 2=INT 3=WIS 4=DEX 5=CON 6=CHA): x
Please type a whole number.
Ability (1=STR 2=INT 3=WIS 4=DEX 5=CON 6=CHA): 7
Please enter a number from 1 to 6.
Ability (1=STR 2=INT 3=WIS 4=DEX 5=CON 6=CHA): 3
```

(The program prints no input echo; the lines above are what you see when typing.)

There is a fourth outcome that is not an error: **end of input** (Ctrl-D, or a script that runs out). `ask_number` returns -1 for it, and its callers then *cancel* instead of asking forever. Forgetting that case turns a pipe that ends early into an infinite loop.

The calling convention shows up everywhere here. `ask_number` keeps its five working values in `rbx`, `r12`, `r13`, `r14`, and a stack buffer, because it calls other functions (which may change every caller-saved register), and saves/restores the callee-saved ones it uses. The comments in the source show how many pushes and how large a `sub rsp` keep the stack 16-byte aligned.

### Command-line arguments

Typing `./args one "two words" three` starts a program with arguments, and until now our programs have ignored them. The kernel puts them on the **stack** before the first instruction runs, in a fixed layout that the System V ABI defines for every process:

```text
[rsp]        argc    the number of arguments, counting the program's own name
[rsp + 8]    argv[0] a pointer to a zero-terminated string: the name as you typed it
[rsp + 16]   argv[1] ...
...          0       a null pointer ends the list
...          envp[0] ... pointers to "NAME=value" strings: the environment variables
...          0       a null pointer ends the list
```

So at `_start`, `[rsp]` is `argc` (this is the number `1` that Chapter 9's `x/2gd $rsp` showed when no arguments were given: just the program name), and `[rsp + 8 + 8*i]` is a pointer to argument *i*. Each string is zero-terminated, so `write_z` can print it. File: [`args.asm`](args.asm):

```gas
    mov   r12, [rsp]                # r12 = argc
    lea   r13, [rsp + 8]            # r13 = address of argv[0]
    ...
    mov   rdi, [r13 + rbx*8]        # argv[ebx]: a pointer to the string
    call  write_z
```

<!-- run: env -i A=1 B=2 C=3 ./args one "two words" three -->
```console
$ env -i A=1 B=2 C=3 ./args one "two words" three
argc = 4
argv[0] = ./args
argv[1] = one
argv[2] = two words
argv[3] = three
environment variables: 3
```

Notice that the shell handled the quotes: `"two words"` arrived as **one** argument. Splitting the line, expanding `*`, and removing quotes are the shell's work; the program just gets the finished list. `env -i A=1 B=2 C=3` gives the program a controlled environment of exactly three variables, which the last line counts: the environment starts right after argv's closing null pointer, so the program finds it with `argv + 8 × argc + 8`. (Run `./args` on its own to count your own shell's variables.) `make test` checks this output.

Two consequences. First, arguments are *text*: `./prog 42` gives the program the two characters `4` and `2`, which `parse_uint` (§10.4) turns into the number, with the same validation. Second, the size of the environment and arguments decides where the stack starts, which is one reason stack addresses differ from machine to machine and run to run (Chapter 9 said "your addresses will differ"; now you can see why).

In C this is `int main(int argc, char **argv)`: the C runtime's `_start` finds `argc` and `argv` exactly as above and calls `main` with them (Chapter 25).

> **Look it up.** `man 2 execve` ([execve(2)](https://man7.org/linux/man-pages/man2/execve.2.html)): how a program is started, and how `argv` and `envp` are passed. The initial process stack is specified in the System V psABI ([x86-64 ABI](https://gitlab.com/x86-psabi/x86-64-abi), "Process Initialization").

## 10.6 OSE Checkpoint B

File: [`projects/ose-character-manager/checkpoint-b/character.asm`](../../projects/ose-character-manager/checkpoint-b/character.asm)

> **Simplified rule** (this book's own, not the OSE table): 3–8 → −1, 9–12 → 0, 13–18 → +1.

<!-- expect: printf '1\nq\n' | ../../projects/ose-character-manager/checkpoint-b/character => STR 10  (mod  0) -->
<!-- expect: printf '1\nq\n' | ../../projects/ose-character-manager/checkpoint-b/character => DEX  9  (mod  0) -->
<!-- expect: printf '1\nq\n' | ../../projects/ose-character-manager/checkpoint-b/character => Name:  Brannoc Thistledown -->
```text
1) Show character sheet
2) Edit an ability score
3) Edit the name
q) Quit
> 1
=== Character Sheet ===
Name:  Brannoc Thistledown
Class: Fighter    Level: 1
-----------------------
STR 10  (mod  0)
INT 12  (mod  0)
WIS 14  (mod +1)
DEX  9  (mod  0)
CON 15  (mod +1)
CHA 11  (mod  0)
```

Options 2 and 3 use the validated input functions. Editing a name shows **validate, then commit**: the new name is read into a temporary stack buffer, checked byte by byte (printable ASCII only, 32 to 126, using the unsigned range trick), and only then copied over the real name. A rejected name leaves the old one untouched. Names are limited to ASCII because correctly handling UTF-8 (Chapter 8) is outside this project; the program says so instead of mangling `René`.

### Tests

An interactive program can still be tested: feed it a script on standard input and compare its output with a saved, reviewed copy.

<!-- run: make -s --no-print-directory -C ../../projects/ose-character-manager/checkpoint-b test -->
```console
$ make test
pass  tests/edit-name-length.in
pass  tests/edit-name-nonascii.in
pass  tests/edit-name-validation.in
pass  tests/edit-score-validation.in
pass  tests/eof-mid-prompt.in
pass  tests/modifier-boundaries.in
pass  tests/show-sheet.in
pass  tests/unknown-choices.in
```

The eight scripts cover: a bad ability number, a bad score (too high, empty, too low), an empty name, a name with a control character, a 33-character name versus a 32-character one, a non-ASCII name, input that ends in the middle of a prompt, and unknown menu choices. `modifier-boundaries` sets the six scores to 3, 8, 9, 12, 13, and 18 and checks the modifiers are −1, −1, 0, 0, +1, +1.

The expected-output files (`tests/*.out`) were produced by the program and then **read by hand** before being accepted; a "golden file" test only protects you if the golden file is right. To check that the harness itself can fail, I changed one expected line and confirmed that `make test` reported `FAIL` with a diff and exited non-zero.

## 10.7 When input overflows a buffer

[`debugging/broken/10-overflow/`](../../debugging/broken/10-overflow/) asks for a name in an 8-byte buffer, but tells `read` it may store 64 bytes. Every short name works. Type `Bartholomew` and the *character's level* changes from 1 to 109.

Nothing is "wrong" as far as the CPU is concerned: the extra letters are written to addresses that really belong to the program, so they are allowed. Memory next to the buffer holds another variable, and the overflow overwrites it. This is a **buffer overflow**, one of the most common and most damaging classes of software bug when the input comes from someone else, because the attacker chooses what gets overwritten. Chapter 2's over-read and Chapter 7's out-of-bounds table lookup were the same mistake pointing the other way.

> **Look it up.** MITRE's [CWE-120: Buffer Copy without Checking Size of Input](https://cwe.mitre.org/data/definitions/120.html) (the standard catalog entry for this weakness).

The cure is this chapter's first habit: every operation that fills a buffer receives that buffer's size. `read_line(buffer, capacity)` does.

## 10.8 Guided exercises

1. In `readline.asm` change the capacity to 32 and test with 31, 32, and 33 characters. What does `edx` say at each length?
2. Input produced on Windows ends lines with *two* bytes, carriage return (13) then newline (10). Run `printf '42\r\n' | ./number`: it is rejected. Why? Fix it in the caller by dropping a trailing byte 13 before `parse_uint`.
3. Add a menu option **4) Edit the level** that asks for a number from 1 to 14 (an arbitrary limit for this exercise) and stores it. Reuse `ask_number`. Test 0, 15, `abc`, and 7.
4. Reject names that begin or end with a space. Where must the check go so that the old name stays untouched?

## 10.9 Independent challenges

**1. Signed input.** Write `parse_int(rdi = text, rsi = length) -> rax = signed value, edx = status` that accepts an optional leading `+` or `-` and returns a signed 32-bit result (−2147483648 to 2147483647). Reuse `parse_uint` for the digits. Think about: `-` alone; `--5`; `5-`; and why the limit for a negative number is one larger than for a positive one. (This is the Chapter 8 `-2147483648` trap, now on the way in.)

**2. Every base to every base.** `convert.asm` knows decimal and hexadecimal. Write the other conversions, one at a time:

1. Copy `convert.asm` and change the hex into **binary**: the input prefix is `0b` (the program's own convention), a digit is `0` or `1`, and one digit is **one bit** (`shl rax, 1`; `and edx, 1`; `shr eax, 1`). A 32-bit number now takes up to 32 digits, so make the line buffer at least 40 bytes. Check that `255` prints `0b11111111`.
2. Do the same for **octal** (prefix `0o` in this program, so that `007` stays decimal; digits `0`–`7`, three bits per digit: `shl rax, 3`, `and edx, 7`, `shr eax, 3`).
3. You now have decimal, binary, octal, and hex. Make programs for the remaining pairs (binary ↔ hex, binary ↔ octal, octal ↔ hex). You can go through a 32-bit value in a register (parse with one base, print in another), or use Chapter 3's shortcut of regrouping the bits (4 bits per hex digit, 3 per octal digit) without going through decimal. Which needs less code?
4. When you have three copies of nearly the same loop, look for what differs: only the base. Write one `parse_base(text, length, base)` and one `write_base(value, base)` that use `imul`/`div` for any base from 2 to 16, and one program that reads `FROM TO NUMBER`, such as `10 16 493`.

Use Python's `int(text, base)` and `format(n, 'x')`, `format(n, 'b')`, `format(n, 'o')` to check your answers on many numbers, as the walkthrough above did.

## 10.10 Broken program

[`debugging/broken/10-overflow/`](../../debugging/broken/10-overflow/): find out why `Bartholomew` changes the level. Use `x/10xb &name` to see the bytes after the read. Then try a **watchpoint** on the level (in GDB, `watch`; in LLDB, `watchpoint set expression`; hint: a plain `watch level` is rejected in assembly, because labels have no type) and describe what you see, and what that tells you about *who* changed the byte.

## 10.11 Documentation exercise

Read `man 2 read`. (a) What does it say about the return value when the count is smaller than what is available? (b) Under what conditions can it return 0? (c) Why does the book's `read_line` read a single byte per call instead of reading a big block and searching it for the newline? Think about the next `read_line` call and what unread bytes would do. (Then think about what a faster design would have to do instead.)

## 10.12 Summary

- Treat all input as hostile or mistaken. Know every buffer's size and pass it on every read.
- A line reader returns a length, a truncation flag, and a distinct end-of-input result.
- Converting text to a number: multiply by 10, add the digit, check the limit at *every* digit. Return a status that says what was wrong. For another base, change the 10 (for hex and the other power-of-two bases the multiply is a shift).
- Validate in layers, give specific messages, and don't change program state until the whole input is valid.
- End of input is a normal event; handle it by cancelling, not looping.
- Share code with `.include` until real linking arrives; test interactive programs by scripting standard input.

## 10.13 Transfer

*Checked:* the code and results below come from `ch10` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

**C.** `fgets(buf, size, stdin)` takes a size, like `read_line`. The old `gets(buf)` took none and cannot be used safely. With GCC, `-std=c99` still accepts it with `warning: 'gets' is deprecated`, but under `-std=c11` and `-std=c17` the program does not compile at all (`error: implicit declaration of function 'gets'; did you mean 'fgets'?`), because the function was removed from the language in C11. `scanf("%d", &n)` reports failure through its **return value**, the status-code style of `parse_uint`: it returned 1 for `42` and 0 for `abc` (leaving `n` untouched).

**Rust.** `read_line` appends to a `String` that grows, so a plain overflow cannot happen: reading a 5,001-byte line left a `String` with capacity 5,001, and a 3-byte line gave capacity 8. And `parse::<u32>()` returns a `Result` that you must handle. Its errors line up with `parse_uint`'s status codes:

```text
"42"         -> Ok(42)
"12x"        -> Err(ParseIntError { kind: InvalidDigit })     parse_uint status 2
""           -> Err(ParseIntError { kind: Empty })            parse_uint status 1
"4294967296" -> Err(ParseIntError { kind: PosOverflow })      parse_uint status 3
```

**Python.** `int("12x")` and `int("")` raise `ValueError: invalid literal for int() with base 10: ...`, and `int("4294967296")` simply returns 4294967296: Python integers have no 32-bit limit, so there is no "too large" case at that size.

In each, the work you did by hand (limit the read, convert, check the range, handle failure) is still being done; the language only decides who has to remember to do it.

**OSE milestone:** **Checkpoint B** — interactive menu, ability modifiers, validated editing of scores and name, with `make test`.
