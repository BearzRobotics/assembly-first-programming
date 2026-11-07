# The OSE character manager

The running project of *Assembly-First Programming*: a small command-line program, written in x86-64 assembly for Linux, that keeps a **party of tabletop role-playing characters**. It starts as a fixed text sheet in Chapter 4 and grows, chapter by chapter, into a program with a menu, validated input, dice, records, a searchable party on the heap, undo, save and load, and a debug build.

> **Rules and trademarks.** The program uses **simplified rules of this book's own** (an ability score of 3 to 8 gives a modifier of −1, 9 to 12 gives 0, 13 to 18 gives +1). No text or tables from any published game are copied. The characters, names, and numbers are invented for the book. This project is independent and is not affiliated with or endorsed by any game's publisher.

## Build and run

You need `llvm-mc` (package `llvm`), the GNU linker `ld` (package `binutils`), and `make`. Each stage of the project is a directory, and each directory builds with `make`:

```console
$ cd ch17-invariants
$ make
$ ./character
```

`make test` runs that stage's tests (some also need `python3`, `strace`, and `lldb`). The finished program of Chapter 17 is in `ch17-invariants/`; it builds three programs: `character` (the program), `character_debug` (the same program with invariant checks), and `character_corrupt` (the debug build with a deliberately planted bug, used only to test the checks).

The user manual is a manual page. Read it without installing anything:

```console
$ man -l docs/ose-character.1
```

## The stages

| Directory | Chapter | What it adds |
|---|---|---|
| `checkpoint-a` | 4 | a fixed character sheet printed with `write` |
| `ch05-modifier`, `ch06-menu`, `ch07-abilities`, `ch08-sheet`, `ch09-sheet` | 5 to 9 | the modifier rule; the main loop and menu; six scores in an array; the sheet built from data; functions |
| `checkpoint-b` | 10 | reading input, validating it in layers, a shared library (`.include`) |
| `checkpoint-c` | 11 | 3d6 ability rolls with a seedable random generator |
| `ch12-records` | 12 | the character as a record with named field offsets |
| `ch13-search` | 13 | a party of four and a search by name |
| `ch14-heap` | 14 | the party on the heap (it can grow) |
| `ch15-collection` | 15 | the party as a growable array (`vec`), a current character, removal by name, undo |
| `ch16-persistence` | 16 | save and load, in a documented text format |
| `ch17-invariants` | 17 | a debug build that checks the party's invariants |
| `ch19-linked` | 19 | the Chapter 12 program built from separate object files and linked |

## How it is built

| File (in `lib/`) | Contains |
|---|---|
| `io.inc`, `io_functions.inc` | `write_num`, `write_z`, `read_line`, `parse_uint`, `strlen`, and the `defstr` and `say` macros |
| `random.inc`, `random_functions.inc` | a xorshift random generator, seeding, and `roll_dice` |
| `character.inc` | the 52-byte character record as named field offsets |
| `heap.inc`, `heap_functions.inc` | the small allocator: `mem_alloc`, `mem_free`, `mem_resize` |
| `vec.inc`, `vec_functions.inc` | the growable array |
| `file.inc`, `file_functions.inc` | `open`, `write_all`, `read_all`, `file_load`, and the atomic `file_save` |

In the latest stage, the **party** is a `vec` of 52-byte records; the **current character** is an index into it, not an address, because the vec's storage can move when it grows; **removal** pushes a copy of the character onto a second vec used as a stack, which is what **undo** pops. Saving and loading are in `persist.inc`, driven by one table of the twelve keys that both the writer and the reader use. Everything follows the System V calling convention, so the functions can be called from C.

Conventions: functions are documented by the comment above them (arguments, results, and which registers they change); labels beginning with `.L` are private to a file and carry the name of their function; text constants are made with `defstr`, which also defines a `_len` constant.

## The save file

Plain text, INI-style, version 1. The specification is the comment at the top of `ch16-persistence/persist.inc` (and the manual page's FILES section). In short: `format=1`, an optional `current=N`, and one `[character]` section per character with twelve `key=value` lines.

## Limitations

- Names are plain ASCII, 1 to 32 characters.
- A save is flushed to disk, but the directory entry for the renamed file is not.
- The rules are the book's simplified ones.
- The program reads from standard input; it has no full-screen interface.
