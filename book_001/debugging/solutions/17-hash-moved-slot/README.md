# Solution — 17-hash-moved-slot  (SPOILER)

**Symptom:** `broken` is `words.asm` with one change. This session crashes on the last line, and nothing earlier looks wrong:

```text
$ printf 'p a 1\np b 2\np c 3\nd a\ng c\n' | ./broken
put a = 1 (new)
put b = 2 (new)
put c = 3 (new)
deleted a (1)
c = Segmentation fault
```

The program prints `c = ` and dies. `g c` worked before the delete, and `c` was never touched.

**How to see it:** the crash is on a line that dereferences the result of `vec_get`, which returns **0** when a row number is past the end. Run under the debugger (GDB shown; LLDB is the same with `register read` and `memory read`):

```console
$ gdb -batch -ex 'run < session.txt' -ex 'p $r13d' -ex 'p *(unsigned*)((char*)&keys+8)' -ex 'x/16gx *(long*)&h' ./broken
Program received signal SIGSEGV, Segmentation fault.
get_word () at broken.asm:234
234	    mov   edi, [rax]
$1 = 2
$2 = 2
0x...4020:	0x00000003e60c2c52	0x0000000000000000
```

- `$r13d` is **2**: the row the index gave `get_word` for `c`.
- `keys` has length **2** (`$2`): the rows are 0 and 1. Row 2 does not exist, so `vec_get` returned 0 and `[rax]` faulted.
- The slot in the table (`0x00000003e60c2c52`) has **3** in its high half (a row is stored plus one, so that is row 2) and the hash `e60c2c52` of `c` in its low half. So the **index** still says `c` is row 2.

That is the whole bug: `d a` is a swap-remove. It moved the last key, `c`, into the hole at row 0, and popped the last row. The columns are right (`k` prints `keys: c b`). The index was not told that `c` moved from row 2 to row 0.

**Root cause:** `delete_word` does three things, and the third is missing in `broken.asm`: (1) remove the deleted row's entry from the index, (2) move the last row's key and value into the hole, and (3) `hmap_retarget`: change the moved key's slot from "row 2" to "row 0". The index stores **row numbers**, so any code that moves a row must update every entry that names it. Here it is one slot (a swap-remove moves one row); an order-preserving removal moves **every** later row and needs `hmap_shift` (§17.8).

**Why it can hide:** a stale slot that points *past the end* is only noticed when something reads that row. It happens to work in other cases: if the program had added another word after the delete (`p d 4`), row 2 would exist again, the lookup of `c` would compare `d` with `c`, fail, and report `c: missing` with no crash. Same bug, a different symptom, further from the cause. The tests of the chapter's own fuzz sessions catch both (the control `words_noretarget` fails 3 of 3).

**Fix:** put the call back (`fixed.asm`):

```text
    call  hmap_retarget             # 3. the moved entry's slot now says "row r13"
```

Then `printf 'p a 1\np b 2\np c 3\nd a\ng c\n' | ./fixed` ends with `c = 3`.

**Lesson:** an index that stores positions is a **second copy of the layout**, and it goes stale the moment the layout changes. Put every change to the rows in **one** function that also updates the index (the OSE stage does this in `index_drop_row`, `index_open_row`, and `index_add_row`), and have a check that rebuilds the truth from the data and compares (`x` runs `index_check`).
