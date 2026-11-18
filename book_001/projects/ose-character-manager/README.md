# The OSE character manager

The running project of *Assembly-First Programming*: a small command-line program, written in x86-64 assembly for Linux, that keeps a **party of tabletop role-playing characters**. It starts as a fixed text sheet in Chapter 4 and grows, chapter by chapter, into a program with a menu, validated input, dice, records, a searchable party on the heap, undo, save and load, and a debug build.

> **Rules and trademarks.** The program uses **simplified rules of this book's own** (an ability score of 3 to 8 gives a modifier of −1, 9 to 12 gives 0, 13 to 18 gives +1). No text or tables from any published game are copied. The characters, names, and numbers are invented for the book. This project is independent and is not affiliated with or endorsed by any game's publisher.

## Build and run

You need `llvm-mc` (package `llvm`), the GNU linker `ld` (package `binutils`), and `make`. Each stage of the project is a directory, and each directory builds with `make`:

```console
$ cd ch26-final
$ make
$ ./character            # or: ./character party.ini     ./character --help
```

`make test` runs that stage's tests (some also need `python3`, `strace`, and `lldb`). The finished program is in `ch26-final/`; it builds `character` (the program), `character_debug` (the same program with invariant checks), and four test-only builds, each with a deliberately planted bug that a check must catch: `character_corrupt` (a bad level), `character_columnbug` (a column that loses an element), `character_indexbug` (an index that misses a removal), and `character_leak` (a forgotten free). `make test` there also runs the **audit** (below).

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
| `ch16-columns` | 16 | the party stored as **columns** (a structure of arrays) instead of an array of records; whole-party commands `h` (rest), `d` (damage), `t` (totals) that read only the columns they need |
| `ch17-hashindex` | 17 | A hash index on the party's names (`lib/hash.inc`, `index.inc`): `6` and `r` look names up through it; add, remove, undo, and rename keep it true; new command `x` prints and checks it. 32 session tests, the fuzz tests, a differential fuzz test against `ch16-columns`, and a control. The finished program (`ch26-final`) adopts it, and a load rebuilds it. |
| `ch18-initiative` | 18 | The Chapter 16 program plus `i` (initiative: a turn order from a priority queue, ties by party number) and `n` (names in alphabetical order from a binary search tree whose comparator reads the name column). A side branch: the later stages are unchanged. 27 of ch16's session tests (new menu lines removed), 7 new sessions, 8 random sessions against a model with its own copy of the random-number generator, 2 controls, `party_test` |
| `ch19-pools` | 19 | The removed characters live in a pool (generational handles); listings are built in a scratch arena; commands g and k. A branch off ch16-columns: same behavior, 32 session tests (27 are Chapter 16's, unchanged apart from two menu lines), 16 random sessions, a stale-handle control build, and an out-of-memory sweep (`ulimit -v`) that checks the program refuses and carries on. |
| `ch20-sorted-views` | 20 | from `ch16-columns`: **`o`** orders the party by name, level, xp, or hit points as an argsort over one column (the data does not move); **`m`** / **`M`** mark and list characters with a **bitset** that follows add, remove, and undo. A branch: the later stages do not build on it |
| `ch21-persistence` | 21 | save and load, in a documented text format |
| `ch22-invariants` | 22 | a debug build that checks the party's invariants |
| `ch24-linked` | 24 | the Chapter 12 program built from separate object files and linked |
| `ch26-final` | 26 | the finished program: command line (`FILE`, `--help`, `--version`), checked output, one current header, an audit, the Chapter 16 columns, and the Chapter 17 name index (`x`; a load builds the new party's index beside the old one and swaps both) |

The stages from Chapter 21 to Chapter 24 keep the record-based party of Chapter 15, so that each chapter changes one thing; the finished program takes the Chapter 16 layout (a **hybrid**: columns in memory, whole records at the edges, where a save file is read and written). The end-of-book challenge in Chapter 26 asks you to take it all the way, and `example-dod/` is one solution. (The finished program also keeps the hash index of Chapter 17, and so does `example-dod/`, with the same `index.inc`: the index holds row numbers, so it does not care how a row is stored. The stages of Chapters 18 to 20 stay side branches of `ch16-columns`.)

## How it is built

| File (in `lib/`) | Contains |
|---|---|
| `io.inc`, `io_functions.inc` | `write_num`, `write_z`, `read_line`, `parse_uint`, `strlen`, and the `defstr` and `say` macros |
| `random.inc`, `random_functions.inc` | a xorshift random generator, seeding, and `roll_dice` |
| `character.inc` | the 52-byte character record as named field offsets |
| `heap.inc`, `heap_functions.inc` | the small allocator: `mem_alloc`, `mem_free`, `mem_resize` |
| `vec.inc`, `vec_functions.inc` | the growable array |
| `party.inc`, `party_functions.inc` | the party as columns (seven vecs): gather and scatter of whole records, search by name over the name column, SSE2 totals, rest, and damage |
| `file.inc`, `file_functions.inc` | `open`, `write_all`, `read_all`, `file_load`, and the atomic `file_save` |

And in the final stage, next to `character.asm`: `cli.inc` (options, usage, `die`, `output_failed`), `persist.inc` (`save_party`, `load_party`, and `load_path`, which the menu and the command line share), and `debugcheck.inc`.

In the finished program (and in `ch16-columns`) the **party** is seven `vec`s, one per field (`lib/party.inc`), and a whole character is **gathered** into a 52-byte record when something needs all of it (the sheet, the save file, undo). Through Chapter 15 it was one `vec` of 52-byte records; the **current character** is an index into it, not an address, because the vec's storage can move when it grows; **removal** pushes a copy of the character onto a second vec used as a stack, which is what **undo** pops. Saving and loading are in `persist.inc`, driven by one table of the twelve keys that both the writer and the reader use. Everything follows the System V calling convention, so the functions can be called from C.

Conventions: functions are documented by the comment above them (arguments, results, and which registers they change); labels beginning with `.L` are private to a file and carry the name of their function; text constants are made with `defstr`, which also defines a `_len` constant.

## Exit statuses

`0` normal end (quit or end of input); `1` cannot continue (no memory, the `FILE` argument unreadable or rejected, output that cannot be written); `2` wrong command line; `70` an invariant failed (debug build). A reader that goes away ends the program with SIGPIPE (shell status 141).

## The audit

`make test` in `ch26-final/` runs, besides the session tests of earlier chapters: `tests/check_cli.py` (options, statuses, `/dev/full`, a closed output, SIGPIPE), `tests/check_abi.py` (every library function keeps the callee-saved registers, using Chapter 25's `abi_check`), `tests/check_leaks.py` (with `strace`: every mapping unmapped and every file closed at exit), and `tests/fuzz_input.py` (hostile random sessions never crash or hang the debug build). Each check is shown to work against a control that is wrong on purpose.

## The save file

Plain text, INI-style, version 1. The specification is the comment at the top of `ch21-persistence/persist.inc` (and the manual page's FILES section). In short: `format=1`, an optional `current=N`, and one `[character]` section per character with twelve `key=value` lines.

## Limitations

- Names are plain ASCII, 1 to 32 characters.
- A save is flushed to disk, but the directory entry for the renamed file is not.
- The rules are the book's simplified ones.
- The program reads from standard input; it has no full-screen interface.
- A read error on standard input is treated as the end of input (status 0).
- The directory-entry limitation of a save, above, is not fixed: the audit lists it as a known risk.
