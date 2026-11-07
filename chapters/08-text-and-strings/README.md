# Chapter 8 — Text and Strings

**Prerequisites:** Chapter 7 (arrays), Chapter 3 (bytes, hex).

**By the end of this chapter you can:**
- Explain that text is just numbers, and use the ASCII table.
- Compare zero-terminated and length-prefixed strings, and say what each costs.
- Explain why UTF-8 makes "number of bytes" and "number of characters" different things.
- Convert a number to decimal text.
- Generate the OSE character sheet from stored data (Checkpoint A, now data-driven).

## 8.1 Text is numbers

A computer stores a **character** as a number, using an agreed table. The oldest and simplest table is **ASCII**, which assigns numbers 0 to 127:

| Range (decimal) | What | Examples |
|---|---|---|
| 0–31, 127 | control codes (not printable) | 0 = NUL, 7 = BEL, 10 = newline |
| 32 | space | |
| 48–57 | digits `'0'`–`'9'` | `'0'` = 48, `'9'` = 57 |
| 65–90 | uppercase `'A'`–`'Z'` | `'A'` = 65 |
| 97–122 | lowercase `'a'`–`'z'` | `'a'` = 97 |

> **Look it up.** Appendix F has the ASCII table and two common "extended ASCII" code pages. `man 7 ascii` has the full table in decimal, octal and hex ([ascii(7)](https://man7.org/linux/man-pages/man7/ascii.7.html)). The assembler writes character constants in single quotes (`'A'`) and strings in double quotes with C-style escapes (`"Hi\n"`): [Characters](https://sourceware.org/binutils/docs/as/Characters.html), [Strings](https://sourceware.org/binutils/docs/as/Strings.html). `.ascii` stores a string as is; `.asciz` adds a terminating zero byte.

Two facts do most of the work:

- **The digit characters are in order starting at 48.** The character for digit *d* is `d + '0'`, and the digit value of a digit character *c* is `c - '0'`.
- **Upper and lowercase letters differ by exactly 32** (`'a'` − `'A'` = 97 − 65), which is a single bit (`0x20`) in the binary.

Something to keep straight: the *number* 5 and the *character* `'5'` (the number 53) are different bytes. Chapter 3 said bits have no meaning until a program decides; this is that idea again.

## 8.2 What is a string?

A **string** is a sequence of characters in memory. Memory does not mark where a string ends, so a program needs a convention. File: [`strings.asm`](strings.asm) shows two.

```gas
zstr:   .asciz "Brannoc"        # zero-terminated: the text, then a 0 byte
pstr:   .byte 7
        .ascii "Brannoc"        # length-prefixed: a length byte, then the text
```

In the debugger (`x/8xb`, in both LLDB and GDB) the two look like this:

```console
(lldb) x/8xb &zstr
0x00402000: 0x42 0x72 0x61 0x6e 0x6e 0x6f 0x63 0x00
(lldb) x/8xb &pstr
0x00402008: 0x07 0x42 0x72 0x61 0x6e 0x6e 0x6f 0x63
```

| | Zero-terminated | Length-prefixed |
|---|---|---|
| Used by | C and the C library; most Linux interfaces that take file names | Pascal; many binary file and network formats |
| Finding the length | scan until the 0 byte (cost grows with length) | read one byte (instant) |
| Can the text contain a zero byte? | **No**, it would end the string early | yes |
| Longest string | unlimited | 255 with a one-byte prefix |
| Forgetting the marker | scan runs past the end: reads other memory | text is cut short or runs on |

The third approach, **pointer plus length**, is what `write` itself takes (`rsi`, `rdx`), and it is what many modern languages use (Rust slices, Go strings). It needs no terminator and no prefix.

In `strings.asm` the first string is measured with a scanning loop and the second with a single `movzx`. Both print `Brannoc`.

## 8.3 Working on the bytes

File: [`upper.asm`](upper.asm). Converting to uppercase is arithmetic on ASCII codes: if a byte is between `'a'` and `'z'`, subtract 32. The test uses the unsigned-compare trick from Chapter 7, so one comparison checks both ends of the range:

```gas
    movzx eax, byte ptr [text + rcx]
    mov   edx, eax
    sub   edx, 'a'                  # 0..25 if the byte was a lowercase letter
    cmp   edx, 'z' - 'a'
    ja    .L_start_skip             # below 'a' wraps to a huge number, so it is skipped too
    sub   eax, 32
    mov   [text + rcx], al
.L_start_skip:
```

```console
$ make && ./upper
BRANNOC THISTLEDOWN, LEVEL 1
```

This works for ASCII letters only. `é` or `ñ` are not between `'a'` and `'z'`, and (next section) are not even single bytes.

## 8.4 Beyond ASCII: UTF-8

ASCII has no `é`, `€`, or `日`. **Unicode** assigns a number (a *code point*) to every character in every writing system. **UTF-8** is the standard way to store those numbers as bytes, and it is what Linux terminals and most files use. UTF-8 keeps ASCII unchanged (code points 0–127 are one byte) and uses 2, 3, or 4 bytes for the rest:

| Code point range | Bytes | Bit pattern |
|---|---|---|
| U+0000 – U+007F | 1 | `0xxxxxxx` |
| U+0080 – U+07FF | 2 | `110xxxxx 10xxxxxx` |
| U+0800 – U+FFFF | 3 | `1110xxxx 10xxxxxx 10xxxxxx` |
| U+10000 – U+10FFFF | 4 | `11110xxx 10xxxxxx 10xxxxxx 10xxxxxx` |

> **Look it up.** The definition is [RFC 3629, §3 *UTF-8 definition*](https://www.rfc-editor.org/rfc/rfc3629#section-3); the table above is its table. On your machine: `man 7 utf-8` and `man 7 unicode` ([utf-8(7)](https://man7.org/linux/man-pages/man7/utf-8.7.html), [unicode(7)](https://man7.org/linux/man-pages/man7/unicode.7.html)). Unicode itself is specified by the [Unicode Standard](https://www.unicode.org/versions/latest/).

So `ï` (U+00EF) is two bytes, `0xC3 0xAF`. You can check: `printf 'ï' | od -An -tx1` prints ` c3 af`.

Every byte after the first in a multi-byte character begins with the bits `10`, called a **continuation byte**. That makes it possible to count *characters* by counting the bytes that are **not** continuation bytes. File: [`utf8.asm`](utf8.asm).

```gas
    movzx eax, byte ptr [text + rcx]
    and   eax, 0xC0                 # keep the top two bits
    cmp   eax, 0x80                 # 10xxxxxx ?
    je    .L_start_continuation     # yes: not the start of a character
    inc   edi
.L_start_continuation:
```

For `"naïve café €5"` the program exits with 13 (the characters), and `p/d $ebx` in the debugger shows 17 (the bytes). Python agrees: `len(s)` = 13 and `len(s.encode())` = 17.

**Why this matters.** Bytes and characters are different numbers, so:

- `write` and buffers deal in **bytes**. Space is measured in bytes.
- Cutting a string at a byte count can cut a character in half. `printf 'na\xc3' | iconv -f utf-8 -t utf-8` prints `iconv: incomplete character or shift sequence at end of buffer`. That is invalid UTF-8, and a terminal will show a replacement symbol. Always cut at a character boundary: a byte that is *not* a continuation byte.
- Character counting, uppercasing, and alignment in columns all need to know about UTF-8. This book keeps its character-sheet data ASCII so the code stays simple, but your program must not assume that *bytes = characters* if you let a user type a name.

## 8.5 Numbers to text

The sheet needs to print scores such as 10 and 15, and `write` only prints bytes. Converting a number to decimal text uses division by 10:

> 1234 ÷ 10 = 123 remainder **4**; 123 ÷ 10 = 12 remainder **3**; 12 ÷ 10 = 1 remainder **2**; 1 ÷ 10 = 0 remainder **1**.

The remainders come out **last digit first**. So the program fills a buffer from its *end* backwards, then prints from wherever it stopped. File: [`itoa.asm`](itoa.asm) ("integer to ASCII"):

```gas
    mov   rdi, offset buf_end
    mov   ecx, 10
.L_start_digit:
    xor   edx, edx                  # div divides edx:eax (Chapter 4)
    div   ecx                       # eax = eax / 10, edx = remainder (the digit)
    add   dl, '0'                   # digit value -> character
    dec   rdi
    mov   [rdi], dl
    test  eax, eax
    jnz   .L_start_digit            # until the quotient is 0
```

The loop tests *after* the first pass (a do-while), so the number 0 still produces the digit `0`. The length printed is `buf_end - rdi`.

```console
$ make && ./itoa
0
7
42
1234567
4294967295
```

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2: *DIV—Unsigned Divide* (reread the operand table; the 32-bit form uses `edx:eax`) and *TEST—Logical Compare*.

The opposite direction (text typed by a user to a number) is Chapter 10.

## 8.6 OSE milestone: the sheet, from data

File: [`projects/ose-character-manager/ch08-sheet/sheet.asm`](../../projects/ose-character-manager/ch08-sheet/sheet.asm)

Checkpoint A typed the whole sheet as text. Now the name, class, level and six scores are stored as data, and the program builds the text:

```gas
name:   .byte name_end - name_text      # length-prefixed
name_text: .ascii "Brannoc Thistledown"
name_end:
class:  .asciz "Fighter"                # zero-terminated
level:  .byte 1
scores: .byte 10, 12, 14, 9, 15, 11
```

The name is stored length-prefixed and the class zero-terminated on purpose, so both appear in one program. The code to print a number, a zero-terminated string, and a block of bytes repeats many times, so it is wrapped in three **macros**: `print`, `print_num`, and `print_z`. Macros are pasted in by the assembler; they are still *not* functions (Chapter 9 turns them into real ones and removes this repetition). The macro `print_z` needs jump labels that don't collide when it is pasted several times, so it uses **macro-local labels** (`.Lscan\@`, `.Lfound\@`): `\@` is replaced by a counter that goes up with every use of the macro, so each copy gets its own labels ([Macro](https://sourceware.org/binutils/docs/as/Macro.html)).

```console
$ make && ./sheet
=== Character Sheet ===
Name:  Brannoc Thistledown
Class: Fighter    Level: 1
-----------------------
STR 10   INT 12   WIS 14
DEX  9   CON 15   CHA 11
```

I checked that the output is **byte-for-byte identical** to Checkpoint A's hand-typed sheet (`diff` reports no difference). Single-digit scores get a leading space so columns line up. Since the layout has room for two digits, a score above 99 is rejected with a message, and exits with status 1. I tested scores of 0, 9, 99 (accepted) and 100 (rejected).

## 8.7 Guided exercises

1. Change `upper.asm` so it converts to **lowercase** instead. (Which range, and add or subtract?)
2. In `strings.asm`, remove the `, 0` from `zstr`. Predict what the scanning loop prints, then run it and look at the bytes with `./strings | od -c`. Explain every extra byte.
3. In `utf8.asm`, change the text to `"日本語"` (three characters). Predict the character and byte counts.
4. Use `man 7 ascii` to find the byte values of `'}'`, `' '`, and the newline, and check them in the debugger with `p/c` and `p/x`.
5. Change `itoa.asm` to print in **hexadecimal**: divide by 16 and look each digit up in the string `"0123456789ABCDEF"`. Test with 255 and 4294967295.

## 8.8 Independent challenge

Make `itoa` handle **negative** numbers: if the number is negative, remember that, negate it (`neg`), convert as before, and put a `-` in front. Test with `-42`, `0`, and `-2147483648`. The last one is the classic trap: why does it still work if you treat the negated value as *unsigned*?

## 8.9 Broken program

[`debugging/broken/08-raw-digits/`](../../debugging/broken/08-raw-digits/) should print `42` and `7`, but the screen shows nothing readable. Do **not** read the code first. Look at the output bytes with `./broken | od -c` and `./broken | cat -A`, compare them to `man 7 ascii`, and write down what the program actually printed. Then find the line responsible.

## 8.10 Documentation exercise

In RFC 3629 §3, find the rule that says which byte patterns are *continuation bytes*, and the rule for the *first* byte of a 3-byte character. Then check by hand that `€` (U+20AC) encodes as `0xE2 0x82 0xAC`. (Hint: write U+20AC in binary, 0010 0000 1010 1100, and fit it into the 3-byte pattern.) Confirm with `printf '€' | od -An -tx1`.

## 8.11 Summary

- Text is numbers: `'A'` is 65, `'0'` is 48, newline is 10. A digit's value and its character differ by `'0'`.
- Strings need a convention for their end: zero terminator, length prefix, or pointer plus length. Each has costs.
- UTF-8 uses 1 to 4 bytes per character, so bytes ≠ characters, and cutting by bytes can split a character.
- Number → text is repeated division by 10, producing digits last-first, so fill the buffer backwards.
- When output looks wrong, inspect the bytes (`od -c`, `cat -A`), not the screen.

## 8.12 Transfer

*Checked:* the code and results below come from `ch08` files in [`reference/language-checks/`](../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

Bytes versus characters, for the string `"naïve café €5"` (13 characters, 17 bytes in UTF-8):

| Language | What it reports |
|---|---|
| **C** | `strlen` = **17** bytes (it scans for the zero byte, the loop you wrote) |
| **Rust** | `len()` = **17** bytes; `chars().count()` = **13** |
| **Python 3** | `len(s)` = **13** code points; `len(s.encode())` = **17** bytes |
| **Zig** | `s.len` = **17** bytes; `std.unicode.utf8CountCodepoints(s)` = **13** |

Three of the four count *bytes* by default and make you ask for characters; Python counts code points and makes you ask for bytes. Either way, bytes and characters are different numbers, as §8.4 showed. And in every language, printing a number means turning it into decimal digits, the job of §8.5.

**OSE milestone:** the character sheet is generated from stored data (name, class, level, six scores).
