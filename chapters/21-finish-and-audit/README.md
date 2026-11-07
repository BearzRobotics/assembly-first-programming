# Chapter 21 — Finish and Audit the OSE CLI

**Prerequisites:** the whole of Part I to IV that the OSE project used: Chapters 12–20 especially (records, the heap, the vec, files, debugging, documentation, linking, the C interface). This is the last chapter of the main text.

**By the end of this chapter you can:**
- Say what "finished" means for a program, as a checklist you can test.
- **Audit** a program from the outside: its command line, its exit statuses, its behavior when output or input goes wrong, its memory and file use, and its adherence to the calling convention.
- Show that each check works, by running it against a build that is wrong on purpose (a **control**).
- Refactor a function that does two jobs, and replace a file header that has become a history with one that describes the file.
- Explain where the program's data lives in memory, and read its control flow from a call graph.
- Keep the manual page, the README, and the program from disagreeing.

## 21.1 What "finished" means

The OSE character manager has been "working" since Chapter 4 in some sense, and the program of Chapter 17 passed all its tests. "Finished" is a stronger claim. My checklist, which I will apply to this program and which you can apply to yours:

| Question | How it is answered here |
|---|---|
| Does it do what its documentation says, and no more? | the manual page, and `docs/check_docs.py`, which fails when they differ |
| Does every input end in a defined way? | random hostile input (§21.3) |
| Does every failure end in a defined exit status, with a message? | the command-line and output checks (§21.4) |
| Does it give back what it takes? (memory, files) | `strace` accounting (§21.5) |
| Do its functions keep the promises of the calling convention? | the Chapter 20 `abi_check` tool on every library function (§21.6) |
| Can someone else find their way around the source? | one current header, a call graph, a memory map (§21.8, §21.9) |
| Is it honest about what it does not do? | a list of known limitations (§21.10) |

None of these questions is answered by "the tests pass", because a test only checks what its author thought of. An **audit** asks questions the author did not write tests for. It has a method, and the method is the main lesson of this chapter.

## 21.2 The method: look from outside, and prove the check can fail

Two rules.

**1. Look from outside.** The checks in this chapter do not read the program's variables. They run the program and watch what a user, a script, or the operating system can see: its output, its exit status, its system calls, its memory map. If a program is correct from the outside, the inside matters less; and outside checks keep working when the inside is rewritten.

**2. A check that cannot fail is worth nothing.** Every audit check here comes with a **control**: a version of the program (or of a library function) that is wrong in exactly the way the check is meant to detect, and the check must report it. Chapter 17 used the same idea for the invariant checks, with `character_corrupt`. Here:

| Audit | Control (wrong on purpose) |
|---|---|
| `tests/check_abi.py` | `deliberately_bad`, a function that changes `rbx` |
| `tests/check_leaks.py` | `character_leak`, a build that forgets one `mem_free` |
| `tests/check_cli.py` | the checks compare exact messages and statuses; the broken program `21-silent-failure` is the control for the output check |
| invariant checks (Chapter 17) | `character_corrupt` |

Controls are not a luxury. §21.5 shows an audit that passed while a leak was present, and what I did about it.

The project directory is `projects/ose-character-manager/ch21-final/`. `make test` there runs everything, including the 27 session tests and the save/load tests of earlier chapters, in about half a minute on this machine.

## 21.3 Hostile input

[`tests/fuzz_input.py`](../../projects/ose-character-manager/ch21-final/tests/fuzz_input.py) builds random sessions out of valid commands and hostile lines, and feeds each to the program on standard input:

- very long lines (31 to 5,000 characters), lines with NUL bytes, bytes above 127, carriage returns;
- huge and negative numbers (`99999999999999999999`, `-1`);
- odd file names: a directory, `/dev/null`, `/etc/passwd`, `/dev/zero`, a path that does not exist;
- a missing final newline.

A session passes if the program exits with status 0 within five seconds. The seed of each round is fixed, so any failure can be replayed; the failing input is saved.

```console
$ python3 -I tests/fuzz_input.py ./character_debug 400
pass  400/400 hostile sessions ended with status 0, no hang
```

The test runs the **debug build**, so a violation of the Chapter 17 invariants would show as status 70. While auditing I also ran 8,500 sessions of the same kind against the Chapter 17 program (a throwaway version of this script, with other seeds): no crash, no hang, no invariant failure. **The honest result of this audit is "nothing found"**, and that is a result worth having: it is evidence about the validation of Chapter 10 and the strict parser of Chapter 16, which were written for exactly this. (It is evidence, not proof: random testing finds the failures it happens to produce.)

`/dev/zero` is the most dangerous name in the list. Loading it would read forever, if `file_load` did not refuse files over 1 MiB (Chapter 16). That limit exists because of this kind of input.

## 21.4 What happens when output fails

The first real finding came from the outside. The Chapter 17 program, started with its output going to a full disk:

```console
$ ./character < /dev/null > /dev/full; echo $?
0
```

Status 0, and every byte of output lost. `/dev/full` accepts writes and refuses them with `ENOSPC` ("No space left on device"), which makes it the standard test for this. The same happened with a closed standard output (`./character >&-`). The cause is the one in broken program `21-silent-failure`: the program called `write` through `write_buf` and never looked at the result.

For a program that prints a menu to a person, this does not matter much. For one in a pipeline (`./character < commands | tee log`), it does: the next program trusts the exit status. The fix has three parts.

**1. Check the write.** In the final build, `write_buf` (in `lib/io_functions.inc`) is conditionally assembled:

```gas
write_buf:
.ifdef CHECKED_OUTPUT
    push  rbx
    mov   rbx, rsi                  # the length: the result of write_buf is the number of bytes written
    mov   rdx, rsi
    mov   rsi, rdi
    mov   edi, 1
    call  write_all                 # Chapter 16: keeps going after a short write, retries after EINTR
    test  rax, rax
    jnz   output_failed             # any error: the including program decides what to do
    mov   rax, rbx
    pop   rbx
    ret
.else
    ...                             # the original: one write system call, result ignored
.endif
```

Two improvements at once: `write_all` finishes short writes (Chapter 16), and an error goes to one place, `output_failed`. Every `say`, `write_z`, and `write_num` in the program reaches `write_buf`, so one change covers all of them. (The `.ifdef` keeps the earlier chapters' builds as they were. The linked builds of Chapter 19 and the C test of Chapter 20 use the original.)

**2. One place that gives up.** `output_failed`, in [`cli.inc`](../../projects/ose-character-manager/ch21-final/cli.inc), writes `character: cannot write output` to standard **error** with a raw system call (it cannot use `write_buf`: that would recurse) and leaves with status 1 through `exit_group`.

**3. Decide which statuses exist, and write them down.** 0 normal end; 1 cannot continue; 2 wrong command line; 70 invariant failure (debug build). They are in the manual page (EXIT STATUS), in `cli.inc`, and in the test.

The check, [`tests/check_cli.py`](../../projects/ose-character-manager/ch21-final/tests/check_cli.py), measures the result:

```console
$ ./character < /dev/null > /dev/full; echo $?
character: cannot write output
1
$ ./character < /dev/null >&-; echo $?
character: cannot write output
1
```

And a **reader that goes away** (the shell pipeline `./character | head -c 1`) is a third case, handled by the kernel: `head` exits, the next `write` would fail with `EPIPE`, and the kernel instead kills the program with `SIGPIPE`, so the shell reports status 141 (128 + 13). The test confirms that the program is ended by the signal and does not hang or keep running (feed it 400 lines of `8` so there is plenty to write). Programs in this book keep the default; a program that ignores `SIGPIPE` (Rust does) sees the error `EPIPE` instead, and must handle it (§21.12).

## 21.5 The audit that missed a leak

Memory: the allocator of Chapter 14 makes one `mmap` per block and one `munmap` per block, so **a block that was never given back is a `mmap` without a `munmap`**. That makes leaks visible from outside, with no tools but `strace`. [`tests/check_leaks.py`](../../projects/ose-character-manager/ch21-final/tests/check_leaks.py) runs sessions under

```console
$ strace -f -e trace=mmap,munmap,mremap,open,openat,close ./character < session
```

and matches every `mmap` with its `munmap` by *address* (counting is not enough: a block freed twice and one leaked would cancel out). It does the same for descriptors: every `open` needs a `close`. At the end of a session nothing may remain. The sessions are the 27 session tests of earlier chapters plus random sessions of add, remove, undo, save, and load.

The control is `character_leak`, assembled with `--defsym LEAK=1`, which skips the `mem_free` of the file's text in `load_path`:

```console
$ python3 -I tests/check_leaks.py ./character_leak 5
FAIL  tests/load-clears-undo.in: 1 block(s) not unmapped (4096 bytes), descriptors still open: []
FAIL  tests/save-load-session.in: 1 block(s) not unmapped (4096 bytes), descriptors still open: []
...
```

The control is reported, so the check *can* fail. That is where I stopped at first, and where the method needed its second half. I then asked a harder question: *which leaks can this check not see?* The check only sees leaks on the paths its sessions take. So I planted a leak somewhere the sessions did not go: I deleted the `vec_free` of the half-built party on the **rejected file** path of `load_path` (exercise 4 reproduces it). The result:

```console
$ python3 -I tests/check_leaks.py ./character 40        # on the program with that leak
pass  27 session tests and the random sessions: every mapping unmapped, every file closed
```

**It passed.** The sessions only ever loaded good files and missing files; a file rejected half way through, the one case where `parse_save` has built part of a party, was never loaded. Run by hand, the leak is plain:

```console
$ printf 'l\n/tmp/rejected.ini\nq\n' | strace -e trace=mmap,munmap ./character 2>&1 >/dev/null | awk '/mmap\(/{m++} /munmap\(/{u++} END{print "mmap",m,"munmap",u}'
mmap 3 munmap 2
```

The fix to the *audit* was to add two sessions that load a file rejected after one character was built and a file with no content, and to put those files in the random sessions' choice of names. With them the same planted leak is reported (`FAIL a session that loads rejected.ini: 1 block(s) not unmapped`). The history is recorded in the docstring of `check_leaks.py`.

The general lesson: **an audit has coverage, and its coverage is a claim**. Ask of every check, "what would I have to break for this to pass anyway?", then break exactly that, and see.

## 21.6 The calling convention, audited

Chapter 20's `abi_check` calls a function with distinctive values in `rbx`, `rbp`, and `r12`–`r15` and reports which came back changed. [`tests/check_abi.py`](../../projects/ose-character-manager/ch21-final/tests/check_abi.py) assembles the whole OSE library into one shared object (`tests/abi_audit_lib.asm`; the audit is a Python program calling the library through `ctypes`, Chapter 20's other-language lesson) and runs `abi_check` on every function with reasonable arguments:

```console
$ python3 -I tests/check_abi.py | tail -4
pass  vec_pop: callee-saved registers preserved
pass  vec_free: callee-saved registers preserved
pass  control: deliberately_bad is reported (mask 1: bit 0 = rbx)
28 library calls audited
```

All preserved. Again, nothing found, with a control to show that nothing is a real answer. (Two practical notes. `ctypes` assumes a function returns a 32-bit `int` and takes 32-bit arguments unless told otherwise; my first version of the audit passed the address of a `vec` as a Python integer and crashed, because the address was cut to 32 bits: the same lesson as §20.19. And the audit proves only that these functions preserve the registers for the arguments I chose; a function with a branch the arguments do not reach is unaudited. It is a floor, not a proof.)

## 21.7 The command line

The program took no arguments at all. A finished command-line program has a command line. File [`cli.inc`](../../projects/ose-character-manager/ch21-final/cli.inc) adds the smallest one that earns the name:

```console
$ ./character --help
Usage: character [FILE]
       character --help | --version
Keeps a small party of characters. Reads one command per line from standard input.
FILE is a save file to load at start. Exit status: 0 ok, 1 cannot continue, 2 bad command line.
$ ./character --version
ose-character 1.0 (Assembly-First Programming)
$ ./character --bogus; echo $?
character: unknown option --bogus
Usage: character [FILE]
       character --help | --version
2
$ ./character party.ini        # the party is loaded before the first prompt
```

The conventions I followed, all from the usual Unix practice and each tested: the usage goes to **standard output** when asked for (`--help`, status 0) and to **standard error** when it is a complaint (status 2); `--` ends the options, so a file can be called `-x` (`./character -- -x`); a lone `-` is a file name, not an option; a second file name is "too many arguments". A file named on the command line that cannot be loaded is **fatal** (status 1, and the menu is never shown), where the same failure inside a session only prints the reason and carries on: a script that starts `character party.ini` wants to know the file was bad.

The code is a lesson in Chapter 10's stack. `_start` reads `argc` from `[rsp]` and `argv` from `rsp + 8` and calls `parse_args(argc, argv)`:

```gas
_start:
    mov   edi, [rsp]                # argc, then argv: the initial stack (Chapter 10)
    lea   rsi, [rsp + 8]
    call  parse_args                # --help, --version, and bad command lines end the program here
    mov   r15, rax                  # r15 = the FILE to load, or 0 (callee-saved: it survives everything below)
```

`parse_args` walks `argv[1]`…, compares each argument with the option names using a six-line `cstr_equal`, and remembers the one file name. It is 80 lines of assembly where the same function in C would be a `getopt` call: that is a good trade to see once, and a good reason to use `getopt` after.

### The refactor that made it possible

Loading a file from the command line needs the part of `load_party` that loads, without the part that asks for a name. The old `load_party` did both jobs in one 60-line function. It is now two (`persist.inc`):

```gas
# load_party(): menu action. Ask for a file name, then load_path.
# load_path(rdi = file name, zero-terminated) -> eax = 1 if the party was replaced, 0 if not (the reason has been printed)
```

`load_party` asks and calls `load_path`; `_start` calls `load_path` with `argv`'s file. The messages ("Loaded 4 characters from ...", the reasons for a rejected file) are unchanged, so the 27 session tests and the save/load tests pass untouched, which is what a refactor is supposed to look like from outside. The audit's `callgraph.py` shows the result: `load_path` is called from `load_party` and from `_start`.

The other cleanup was documentation of the source. The head of `character.asm` had grown, chapter by chapter, into nine stacked change notes ("Chapter 17: ..., earlier header (Chapter 16) follows..."). It is now one header that describes the file as it is (structure, data, rules, builds); the history lives in the stage directories and in git, where it belongs.

## 21.8 Where the data lives

A program's memory is no mystery once you look. [`tour/memmap.py`](../../projects/ose-character-manager/ch21-final/tour/memmap.py) starts the program, waits until it is blocked in `read` waiting for a command (the kernel says so in `/proc/PID/syscall`), then reads the process's memory map from `/proc/PID/maps` and its actual bytes from `/proc/PID/mem`:

```console
$ python3 -I tour/memmap.py ./character
region                                size  perms  contents
0x000000400000-0x000000401000     4096  r--p  character
0x000000401000-0x000000404000    12288  r-xp  character   <- `_start` is at 0x402da0
0x000000404000-0x000000405000     4096  rw-p  character
0x000000405000-0x000000406000     4096  rw-p  (anonymous)   <- `party` is at 0x405010   <- `undo` is at 0x405028   <- `choice` is at 0x405000
0x751fab942000-0x751fab943000     4096  rw-p  the storage of `party` (a vec block)
0x751fab943000-0x751fab947000    16384  r--p  [vvar]
0x751fab947000-0x751fab949000     8192  r--p  [vvar_vclock]
0x751fab949000-0x751fab94b000     8192  r-xp  [vdso]
0x7ffdbcd72000-0x7ffdbcd94000   139264  rw-p  [stack]

vec            at   storage pointer  length capacity element size
party    0x405010    0x751fab942010       4        4           52
undo     0x405028               0x0       0        0           56
```

(The addresses of the high regions change on every run: the kernel randomizes them.) Reading it from the top:

- **`0x400000`, read-only** (4 KiB): the ELF headers, from Chapter 19.
- **`0x401000`, read and execute** (12 KiB): the program's code. This is the `.text` section: 8,276 bytes of instructions and read-only data, rounded up to whole pages. Not writable: a program cannot change its own code by accident, which is why a wild store into it faults.
- **`0x404000`, read and write**: the initialized data (`.data`: the menu strings, the party template).
- **`0x405000`, read and write, anonymous**: the `.bss`, 200 bytes of variables that start as zero (`choice`, `party`, `undo`, `current`, ...). `party` and `undo` are *vec descriptors* here: 20 bytes each, with the layout from Chapter 15: a pointer to the storage, a length, a capacity, an element size.
- **The block at `0x751f...`**: the party's storage. It is an anonymous mapping of exactly one page from `mem_alloc`. The `party` descriptor points to its address plus `0x10`: the allocator's 16-byte header (Chapter 14), as the test confirms (the pointer ends in `0x010`). Four characters of 52 bytes use 208 of its 4,080 usable bytes.
- **`[stack]`**: where the rest of the program's calls and local variables live. `[vvar]`, `[vvar_vclock]`, and `[vdso]` belong to the kernel, which maps them into every process so that things like reading the clock need no system call.
- **The undo stack starts empty and has no storage at all** (`pointer 0x0`, capacity 0): a vec allocates on its first push. Remove one character and a second block appears.

Watch it change:

```console
$ python3 -I tour/memmap.py ./character 7 Pip | tail -3        # add a fifth character
vec            at   storage pointer  length capacity element size
party    0x405010    0x7516fe240010       5        8           52
undo     0x405028               0x0       0        0           56
$ python3 -I tour/memmap.py ./character r "Pip Underbough" | tail -3   # remove one
party    0x405010    0x7bc8c3141010       3        4           52
undo     0x405028    0x7bc8c3140010       1        4           56
```

The fifth character did not fit in a capacity of 4. The vec asked the allocator for a bigger block (capacity doubles to 8), copied the four records, and gave the old block back: the storage pointer after the add is a *different address*. This is exactly why Chapter 14 and the header of `character.asm` insist that no code keeps the address of a character across a call that can add one: that address now belongs to a block that has been unmapped. And it is why `current` is an **index** and not a pointer.

`tests/check_tour.py` checks each of these statements against the running program (page-sized anonymous block, pointer ends in `0x010`, 4 → 8 on the fifth add, empty undo stack with no storage, 56-byte undo entries, code read-only and executable). If a later change breaks one, the chapter text becomes false and the test says so.

## 21.9 How control flows

The main loop is a straight line: print the menu, read a line, dispatch on its first character, return to the top. The program's *shape* is the call graph, and `tour/callgraph.py` reads it from the source. A **function** here is a code label not beginning with `.L`; an edge is a `call` or `jmp` to another function (`say` counts as a call to `write_buf`).

```console
$ python3 -I tour/callgraph.py --depth 1
_start
- parse_args
- vec_init
- vec_push
- write_buf
- rng_seed_system
- rng_seed
- load_path
- err_z
- die
- check_party
- read_line
- get_current
- show_sheet
- edit_score
- edit_name
- roll_scores
- set_seed
- find_character
- add_character
- list_party
- choose_character
- remove_character
- undo_remove
- save_party
- load_party
- vec_free
```

(`check_party` is called only in the debug build.) One command at depth 2 shows what a menu action is made of:

```console
$ python3 -I tour/callgraph.py remove_character --depth 2
remove_character
- write_buf
    - write_all
- read_line
- find_by_name
    - name_equal
- vec_get
- vec_push
    - vec_reserve
- write_p
    - write_buf
- vec_remove
- write_num
    - write_buf
```

Reading it: `remove_character` asks (`write_buf`), reads the name (`read_line`), finds it (`find_by_name`), copies the record plus its old index onto the undo stack (`vec_get`, `vec_push`), and removes it (`vec_remove`). The tree is a layered design made visible: menu actions at the top; the party, the sheet, and the file functions below; the vec and the heap below those; and at the bottom `write_all`, the one function that makes the `write` system call. The same tool answers "who depends on this?":

```console
$ python3 -I tour/callgraph.py --callers mem_free
file_load
load_path
mem_resize
vec_free
```

If you change `mem_free`, those four functions are the ones to retest. (The graph is built from the source text, so it shows calls that exist, not calls that will happen. Calls through a register, as in Chapter 20's `call rax`, are invisible to it, and the program has none.)

Chapters 5 to 17 explained each of these pieces one at a time. The program is 3,297 lines in all (the program, `cli.inc`, `persist.inc`, `debugcheck.inc`, and the library's `.inc` files), 73 functions, and an 8,276-byte `.text`. That a person can hold its structure in their head is the result of the habits of the earlier chapters: one job per function, pointers in `rdi`, results in `rax`, a comment above each function, a test for each claim.

## 21.10 What is left, honestly

Things I know the program does not do well, and decided not to fix; the manual page's BUGS section and the project README say them too:

- **Names are plain ASCII**, 1 to 32 characters.
- **The directory entry of a saved file is not flushed.** After `rename`, the data is on disk (Chapter 16's `fsync`), but the directory change may not be, so after a power failure the previous save can reappear. The fix is a second `fsync`, on the directory; I left it, and said so, because the failure needs a power cut at a specific moment and I cannot test it here.
- **A read error on standard input is treated as the end of input**, and the program says "Goodbye" and exits 0. `read_line` returns −1 for both. (The output side was fixed in §21.4 because a script can observe the difference; for the input side, a closed standard input cannot be told from an empty one by anything downstream.)
- **Randomness**: the dice come from a fast simple generator seeded from `getrandom` (Chapter 11). They are fine for a game and unsuitable for anything an attacker must not predict.
- **No locking**: two copies of the program saving the same file race. The atomic rename means neither damages the file, but the later one wins.
- **The audit proves less than it appears to.** Random input finds what random input finds. The ABI audit tests the arguments I chose. The leak audit sees the paths its sessions take (§21.5 showed one it did not).

Writing this list is part of finishing. A reader who finds a limit you did not state loses trust in everything you did state.

## 21.11 Guided exercises

Solutions are in `exercises/solutions/ch21/` (`python3 -I check_ch21.py` re-checks them).

1. **A file called `--help`.** Predict, then run: `./character -- --help < /dev/null; echo $?`. What does the program do with a file named `--help` after `--`, and which of the two outputs (standard output, standard error) says what?
2. **Watch a vec grow.** With `tour/memmap.py`, find the storage pointer of `party` at start, and after adding one character. Predict first: does the pointer change? Does the capacity? What happened to the old block?
3. **Who frees a vec?** Use `callgraph.py --callers vec_free`. Which functions call it? For each, say which vec it frees and when.
4. **Plant a leak and see whether the audit notices.** In `persist.inc`, delete the two lines that free `ps_vec` on the rejected-file path of `load_path`. Build, and run `tests/check_leaks.py` with the *original* sessions in mind: would it catch it? (It does now, because of §21.5. Delete the two bad-file sessions from a copy of the script and see.) Then say, in one sentence, which comment in `persist.inc` told you the free was required.
5. **Break an exit status.** Make `output_failed` exit with status 0 instead of 1. Which line of `check_cli.py` fails, and why is that a better failure than a human noticing?
6. **Break the convention.** In `lib/vec_functions.inc`, make `vec_get` start with `mov rbx, 7` (it uses `rbx` without saving it). Run `tests/check_abi.py`. Which call is reported, and with which mask? (Undo the change afterwards: `git checkout lib/vec_functions.inc`.)

## 21.12 Independent challenge

Add an option **`--list FILE`**: load `FILE`, print the party (the same text as option 8), and exit with status 0 without showing the menu. The loading must be the same `load_path` the menu uses; a missing or bad file is status 1 as for `FILE`. Change the manual page and `check_docs.py` as well: the test must fail until the page documents the new option. Then write the `check_cli.py` lines for it, including the case `--list` with no file (what should it print?).

## 21.13 Broken programs

Two, in `debugging/broken/`.

- [`21-leaked-block/`](../../debugging/broken/21-leaked-block/): the output is right and the exit status is 0, yet the program loses memory. Find which input loses it, with `strace` and a counting one-liner, and say which path forgets what it owns.
- [`21-silent-failure/`](../../debugging/broken/21-silent-failure/): `./report > report.txt && echo done` says `done` when the disk is full. Reproduce it with `/dev/full`, find the system call result the program ignored, and fix it.

## 21.14 Documentation exercise

1. In `man 4 full`, find what writing to `/dev/full` does. What error does `write` return, and what is the corresponding message?
2. In `man 7 signal`, find the default action of `SIGPIPE`, and in `man 2 write` the condition under which `write` returns `EPIPE`.
3. In `man 1 head`, find the option that makes it read only the first N bytes. Which one did the audit use?
4. In `man 5 proc_pid_syscall`, find what `/proc/PID/syscall` contains and what the first number means, and what it shows for a process that is not in a system call. How does `memmap.py` use it? (`man 5 proc_pid_maps` and `man 5 proc_pid_mem` describe the other two files it reads.)
5. Read the OSE manual page again (`man -l docs/ose-character.1`) with the program's source beside it. Find one claim of the page that no test checks. Write the test.

## 21.15 Summary

- "Finished" is a checklist you can test: documented behavior, defined results for hostile input and for failures, resources returned, conventions kept, a source others can read, and an honest list of limits.
- An **audit** looks at the program from outside (output, exit status, system calls, memory map) and **each check is shown to fail** against a control that is wrong on purpose.
- A check has **coverage**. The leak audit passed while a leak existed, because no session took that path; planting a bug where the audit does not look is how to find holes in it.
- Output must be checked like any other system call. `/dev/full`, `>&-`, and `| head -c 1` are the three tests. The program makes one place give up and says so in its exit status and on standard error.
- A command line is `argc` and `argv` from the initial stack, a few conventions (`--help`, `--version`, `--`, exit status 2), and tests for each.
- A function that does two jobs (`load_party`: ask, then load) is split when a second caller needs one of them.
- The party's data lives in anonymous one-page blocks from the allocator, with descriptors in `.bss`; capacity doubles by allocating a new block and freeing the old, which is why `current` is an index.
- The call graph, read from the source, shows the layers; `--callers` shows the cost of changing a function.
- State the limits you did not fix.

## 21.16 Transfer: other languages

The most useful lesson of this chapter to carry elsewhere is the first finding: **what does your language do when printing fails?** I ran the same one-line program, "print a line", in C, Rust, Zig, and Python, with standard output sent to `/dev/full`, and with the reader gone (`| head -c 0`), and looked at the exit status. The sources and the Makefile target are in `reference/language-checks/` (`make ch21`). Tested with gcc 15.2, rustc 1.99.1, Zig 0.17.1, and Python 3.14.4.

| Language | printing to `/dev/full` | reader gone |
|---|---|---|
| C (`printf`) | status **0**, nothing reported | killed by SIGPIPE: status 141 |
| Rust (`println!`) | panics (`failed printing to stdout: No space left on device (os error 28)`): status 101 | panics: status 101 |
| Zig (`writer.flush()`, `try`) | returns the error `WriteFailed`: status 1 and a stack trace | the same: status 1 |
| Python (`print`) | "Exception ignored while flushing sys.stdout: OSError: [Errno 28]": status 120 | `BrokenPipeError`: status 120 |

The C result is the **broken program of this chapter**, in the standard library: `printf` writes into a buffer, the buffer is flushed when the program exits, the flush fails, and nobody looks at the result: status 0. (A careful C program checks the result of `fflush(stdout)` before returning; I did not test that variant here.) The other three languages do notice, in three ways: Rust treats it as a bug in the program and panics; Zig makes the error a value you must handle (`try`); Python reports it at exit with its own status, 120. In Rust, Zig, and Python the "reader gone" case is an ordinary error, not the signal that ended the C program: those runtimes evidently do not leave `SIGPIPE` at its default action (I believe Rust and Python set it to be ignored at start-up, but I only measured the results above).

None of the four is "right". The point is the one the assembly program taught: **you cannot assume the answer, you have to look at the exit status**, and a language that decided for you may have decided differently from the one you used last week.

**OSE milestone:** the character manager is finished: a command line, checked output, a refactored loader, an audit with controls, a manual page that a test keeps true, and a list of what it does not do. `make test` in `projects/ose-character-manager/ch21-final/` runs all of it.
