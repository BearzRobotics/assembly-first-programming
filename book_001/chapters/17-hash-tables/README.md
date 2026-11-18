# Chapter 17 — Hash Tables

**Prerequisites:** Chapters 9 (functions), 12 (records), 13 (algorithms and the cost of a search), 14 (dynamic memory), 15 (the `vec`), and 16 (cache lines, columns, and "an index, not a pointer").

**By the end of this chapter you can:**
- Explain how a **hash table** finds an entry without looking at the others, and why it can be wrong in only one direction (a **collision**), which the design must then repair.
- Compute **FNV-1a** by hand and in assembly, and say why each of its two steps (XOR a byte in, multiply by a prime) is there.
- Lay out a table of **slots**, choose a power-of-two size so that `and` replaces a division, and follow a **linear probe** for an insert, a lookup that succeeds, and one that fails.
- Say how full a table may be (the **load factor**), grow it by placing every entry again from its *stored* hash, and compare the cost with the textbook formula.
- **Delete** with a **backward shift**, explain what a hole does to a probe, and say what the alternative (a **tombstone**) costs.
- Measure what a **bad hash** does.
- Use a table as an **index** into columns (a **set** or a **map**), and keep it in step when rows move: `retarget` after a swap-remove, `shift` after an ordered remove.
- Say what the standard libraries of C, Rust, Zig, and Python do differently.

<!-- diagrams: 14 -->

## 17.1 Finding without looking

Chapter 13 found a character by name by looking at the names one at a time, and counted the cost: on average half of them. A **binary search** needs fewer looks, but it needs the names *in order*, and keeping them in order means moving the others every time you add one. A **hash table** does something different. It computes, from the name itself, **where the entry should be**, and looks there first.

```text
  +-----------------+----------------------------------+-----------------------------------+
  | search          | what it looks at                 | what it needs                     |
  +-----------------+----------------------------------+-----------------------------------+
  | linear          | 1, 2, 3 ...: about n / 2 names   | nothing                           |
  | binary          | the middle, a half ...: log2 n   | the names kept in sorted order    |
  | hash table      | one slot, worked out from the    | spare room in the table, and a    |
  |                 |   key (a few more if crowded)    |   good hash function              |
  +-----------------+----------------------------------+-----------------------------------+
```

How big is the difference? [`bench.asm`](bench.asm) stores 5000 names (`name0` to `name4999`) in a column of 33-byte entries, exactly like the party's name column, and looks every one of them up once, in a scrambled order, two ways. The counts are exact:

<!-- run: ./bench | grep -v 'took\|faster' -->
```text
5000 names, 5000 lookups
linear search:  examined 12502500 names in all
hash index:    read 8527 slots and compared 5000 keys; the stored hash matched a different key 0 times
```

<!-- expect: ./bench => examined 12502500 names in all -->
<!-- expect: ./bench => read 8527 slots and compared 5000 keys -->
The linear search examined **12,502,500** names to answer 5000 questions (an average of 2,500.5 per question, as Chapter 13 predicted). The hash index read **8,527** slots in all, about 1.7 per question, and read the bytes of a name only **5,000** times: once per question, for the name it was looking for. That is the whole idea. The timings say the same thing: one pass of 5000 lookups took about 40 ms with the linear search and about 0.2 ms with the hash index on the machine used in Chapter 16 (a ratio of roughly 150 to 200; it varies from run to run, and both versions include the work of making the text of the name).

The price: the hash index needs memory (8,192 slots of 8 bytes, 64 KiB, for these 5,000 names), it has to be kept true when names change (§17.8), and a lookup can cost much more than 1 when something is wrong with the hash (§17.7).

## 17.2 A hash function

A **hash function** turns a key (here, a string of bytes) into a number of fixed size. Two things are wanted of it. It must be **deterministic**: the same key always gives the same number, or the entry would never be found again. And it should **spread** keys out: keys that look alike (`key12`, `key21`, `key13`) should land far apart, because the table will use only a few of the number's bits.

The function this chapter uses is **FNV-1a**, with 32 bits. Start from a fixed odd number. For each byte of the key: **XOR the byte in**, then **multiply by a prime**.

<!-- listing: ../../projects/ose-character-manager/lib/hash_functions.inc:58-70 -->
```asm
hash_fnv1a:
    mov   eax, 0x811c9dc5
    xor   ecx, ecx
.Lhash_fnv1a_next:
    cmp   rcx, rsi
    jae   .Lhash_fnv1a_done
    movzx edx, byte ptr [rdi + rcx]
    xor   eax, edx
    imul  eax, eax, 0x01000193
    inc   rcx
    jmp   .Lhash_fnv1a_next
.Lhash_fnv1a_done:
    ret
```

Why those two steps? The multiplication moves each bit's influence *upward*: a change in a low bit of the product changes higher bits, never lower ones. The next XOR then brings the next byte in at the bottom. After a few bytes every bit of the input has been carried upward through the number, and every bit of the output depends on all of them. Here is the whole computation for the one-letter key `a`:

```text
  +------------------+   XOR 'a' = 0x61   +------------------+  * 0x01000193  +-----------------+
  | start 0x811c9dc5 | -----------------> |    0x811c9da4    | -------------> | FNV-1a("a")     |
  +------------------+                    +------------------+                |   0xe40c292c    |
                                                                              +-----------------+

   the multiply: 0x01000193 = 2^24 + 0x193, so h * 0x01000193 = (h << 24) + h * 0x193  (mod 2^32)
        h << 24    = 0xa4000000        (only the low byte, 0xa4, survives a shift by 24 in 32 bits)
        h * 0x193  = 0x400c292c
        sum        = 0xe40c292c
```

The result is the published test value, and `hash_test` checks three of them: the hashes of the empty key, of `a`, and of `foobar` are, in that order, <!-- expect: ./hash_test => 811c9dc5, e40c292c, bf9cf968 -->811c9dc5, e40c292c, bf9cf968 (the empty key is just the starting number, `a` is the computation above, and `foobar` goes round the loop six times). Exercise 1 asks you to follow the computation by hand.

**Equal names must hash equal, even in different cases.** The party finds names *without regard to the case of A to Z* (`name_equal`, §13.8). If `Isolde` and `ISOLDE` hashed differently, a lookup of one would never find the other. `hash_fnv1a_fold` is the same loop with one change: a byte from `A` to `Z` has 32 added before it is mixed in, so it becomes the lower-case letter. Only those 26 bytes: `@` and the backquote must stay different. `hash_test` checks both: <!-- expect: ./hash_test => Zenobar and zENOBAR as the same -->it says the folding hash treats Zenobar and zENOBAR as the same, but `@` and a backquote as different.

> **A hash is not a checksum and not encryption.** FNV-1a is fast and spreads honest keys well. It is *not* hard to invert, and anyone who knows it can produce a thousand different keys with the same hash. Where keys come from strangers, that matters (§17.7).

## 17.3 A table of slots

The table is an array of **slots**. A slot is eight bytes: the 32-bit hash of the key, and a **row number** that says where the entry's data lives (the data is *not* in the table; §17.8 explains why). The number of slots is always a **power of two**, so that the slot for a hash is just its low bits:

```text
   slot number  =  hash  AND  (slots - 1)                   (the "home" slot of the key)

   hash 0xe40c292c = 1110 0100 0000 1100 0010 1001 0010 1100

  +--------------+-----------+-------------------------------+------------------------------+
  | table size   | AND with  | the low bits of the hash kept | slot for hash 0xe40c292c     |
  +--------------+-----------+-------------------------------+------------------------------+
  | 16 slots     | 0xf       | 1100                          | 12                           |
  | 32 slots     | 0x1f      | 0 1100                        | 12                           |
  | 256 slots    | 0xff      | 0010 1100                     | 44                           |
  +--------------+-----------+-------------------------------+------------------------------+
```

An `and` does what a division (`hash mod slots`) would, in one cycle instead of dozens. That is the reason for the power of two, and also the reason the hash must mix its *low* bits well (§17.2): the mask throws the high bits away.

```text
   one slot: 8 bytes
   63               32 31                0
  +-------------------+-------------------+            an all-zero slot is EMPTY
  |    row + 1        |  hash (32 bits)   |
  +-------------------+-------------------+

   eight slots fill one 64-byte cache line
  +------+------+------+------+------+------+------+------+
  | slot | slot | slot | slot | slot | slot | slot | slot |
  |  0   |  1   |  2   |  3   |  4   |  5   |  6   |  7   |
  +------+------+------+------+------+------+------+------+
```

Two details. **The row is stored plus one**, so that a slot holding row 0 is not all zeros: a freshly allocated block is zero-filled (Chapter 14), and "all zero" can then mean "empty" with no extra field. And a **slot holds the hash**, not just the row, for a reason that §17.9 measures: a lookup can rule out a slot by comparing two 32-bit numbers, without touching the key.

The table is described by a small record, the `hmap` (32 bytes, like the `vec` of Chapter 15):

```text
  +--------+--------+-------+--------------------------------------------------------------+
  | offset | size   | field | meaning                                                      |
  +--------+--------+-------+--------------------------------------------------------------+
  |   0    | 8      | slots | address of the slot array (0 while there is none)            |
  |   8    | 4      | mask  | the number of slots minus one                                |
  |  12    | 4      | count | how many entries                                             |
  |  16    | 8      | eq    | the caller's key-comparison function: a FUNCTION POINTER     |
  |  24    | 8      | ctx   | a value handed to that function (a pointer to the caller's data) |
  +--------+--------+-------+--------------------------------------------------------------+
```

`hmap.eq` is the part that is new. The table never reads keys itself, so when a stored hash matches, it **calls the caller's function** through the pointer, `call qword ptr [rbx + hmap.eq]`, and passes the row, the key, and the key's length. The same table code then serves an index on the party's names, on a list of words, or on lines of text, because the caller says how a row's key is found. (A function pointer is just an address in memory that you `call`, like the address of `write_num`; C's `qsort` takes one for its comparison.)

## 17.4 Collisions: linear probing

Two different keys can have the same home slot. That is a **collision**, and with 2^32 possible hashes and a few hundred slots it is certain to happen. This table uses **linear probing**, the simplest repair: if the home slot is taken, try the next one, and the next, wrapping round at the end.

[`words.asm`](words.asm) is a map from words to numbers. Its `t` command prints the table slot by slot. Insert eight words and look:

<!-- run: printf 'p pear 1\np apple 2\np plum 3\np fig 4\np kiwi 5\np date 6\np berry 7\np grape 8\nt\nh\n' | ./words | grep -v '^put' -->
```text
slot 0: hash 27a2b5ef row 6 berry
slot 1: hash ac77f1d0 row 7 grape
slot 5: hash c1e49a15 row 3 fig
slot 9: hash bffdf499 row 4 kiwi
slot 10: hash d472dc59 row 5 date
slot 11: hash b6adb06b row 2 plum
slot 13: hash d01fc26d row 0 pear
slot 15: hash 10bc2abf row 1 apple
disp 0: 5 #####
disp 1: 3 ###
```

```text
   home slot of each word (the hash AND 15):
      pear 13, apple 15, plum 11, fig 5, kiwi 9, date 9, berry 15, grape 0

 +-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+
 |berry|grape|     |     |     |fig  |     |     |     |kiwi |date |plum |     |pear |     |apple|
 +-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+-----+
  0     1     2     3     4     5     6     7     8     9     10    11    12    13    14    15   
  (15)  (0)                     (5)                     (9)   (9)   (11)        (13)        (15) 
   (first row of numbers: the slot; second row, in brackets: each entry's home slot)
   berry's home is 15, but slot 15 holds apple: it wrapped round to slot 0. grape's home is 0 (taken
   by berry): slot 1. date's home is 9 (taken by kiwi): slot 10.
```

`date` and `kiwi` both live at home slot 9: `kiwi` came first, so `date` took the next free slot, 10. `berry` and `apple` share home 15, and `berry` wrapped round to slot 0. `grape`'s home is 0, but `berry` was already there, so `grape` is in slot 1. The **displacement** of an entry is how many slots it sits from its home; `h` counts them: five entries at displacement 0, three at displacement 1.

A **lookup** repeats the walk. It starts at the home slot and goes on until it finds the key or reaches an **empty** slot, which proves the key is not in the table, because an insert would have used that slot. At each slot it first compares the **stored hash** with the hash it is looking for; only when they match does it ask the caller's `eq` function to compare the key. [`probe_demo.py`](probe_demo.py) prints the walk for three lookups in this very table:

<!-- run: python3 -I probe_demo.py -->
```text
find "plum": hash b6adb06b, home slot 11
  slot 11: stored hash matches: read row 2 ("plum"): equal, found
  1 slots read, 1 keys compared
find "date": hash d472dc59, home slot 9
  slot  9: stored hash bffdf499 differs: no key is read
  slot 10: stored hash matches: read row 5 ("date"): equal, found
  2 slots read, 1 keys compared
find "lemon": hash c8c141d0, home slot 0
  slot  0: stored hash 27a2b5ef differs: no key is read
  slot  1: stored hash ac77f1d0 differs: no key is read
  slot  2: empty: not here
  3 slots read, 0 keys compared
```

Look at `date`. Slot 9 holds `kiwi`: the stored hash differs, so **no key bytes are read**. Slot 10 matches, the caller's function reads row 5 once, the keys are equal, done. Two slots, one key comparison. And `lemon`, which is not there, costs three slots and **no** key comparison at all: its walk ends at the empty slot 2.

The insert in assembly is exactly that walk, followed by writing the slot:

<!-- listing: ../../projects/ose-character-manager/lib/hash_functions.inc:244-261 -->
```asm
    mov   rdi, [rbx + hmap.slots]
    mov   ecx, [rbx + hmap.mask]
    mov   eax, r12d
    and   eax, ecx                  # the home slot
.Lhmap_insert_probe:
    cmp   qword ptr [rdi + rax*8], 0
    je    .Lhmap_insert_place
    inc   eax
    and   eax, ecx                  # the next slot, wrapping round
    jmp   .Lhmap_insert_probe
.Lhmap_insert_place:
    lea   rdx, [r13 + 1]            # row + 1, so that a slot holding row 0 is not all zeros
    shl   rdx, 32
    mov   ecx, r12d
    or    rdx, rcx                  # the hash in the low half
    mov   [rdi + rax*8], rdx
    inc   dword ptr [rbx + hmap.count]
    mov   eax, 1
```

`rdi` is the slot array, `ecx` the mask, `eax` the slot being tried. `and eax, ecx` after `inc` is the wrap-round: from slot 15, `16 AND 15` is 0.

## 17.5 How full, and growing

A table that is nearly full has long runs of occupied slots, and a walk that starts in a run must go to its end. The **load factor** is the fraction of slots in use. The textbook result for linear probing (Knuth, *The Art of Computer Programming*, vol. 3, §6.4), for keys whose hashes behave like random numbers, is that a lookup reads on average `(1 + 1/(1-a))/2` slots when the key is there, and `(1 + 1/(1-a)^2)/2` when it is not, where `a` is the load factor. [`knuth.py`](knuth.py) evaluates it:

<!-- run: python3 -I knuth.py -->
```text
load   key found   key missing    (slots read, on average)
 25%       1.17          1.39
 50%       1.50          2.50
 75%       2.50          8.50
 90%       5.50         50.50
1000 keys in 2048 slots: load 48.8%, a hit reads 1.48 slots, so 0.48 beyond the home slot
```

Up to half full the cost is small. Past three quarters it rises steeply, and a missing key at 90% costs about fifty slots. So the table **grows before it is full**: `hmap_reserve` doubles the number of slots whenever one more entry would make it more than **three quarters** full. The first table has 16 slots, so it grows when the 13th entry arrives:

<!-- run: ./words < grow.in | grep -v '^put' -->
```text
12 words, 16 slots
13 words, 32 slots
disp 0: 13 #############
```

Does the theory describe the real table? `hashquality.asm` (next section) puts 1000 keys in 2048 slots, a load of 48.8%, and measures the average displacement: <!-- expect: ./hashq_0 => average displacement: 0.47 --> **0.47**. The formula says 0.48. The theory is good.

**Growing** allocates a new, larger array and places every entry in it again. The important detail is *where the hash comes from*. Every slot **stores** its hash, so the new home slot is just `stored hash AND new mask`. No key is read and no `eq` function is called, however long the keys are. `hash_test` checks that: <!-- expect: ./hash_test => 200 inserts, with all the growing, never called the key comparison -->200 inserts, with all the growing, never called the key comparison.

```text
  +----------+-------+------------------+-----------+---------------------------+
  | old slot | entry | low byte of hash | bit 4 of  | HOME in the new table     |
  | (of 16)  |       |                  | the hash  | (hash AND 31, 32 slots)   |
  +----------+-------+------------------+-----------+---------------------------+
  |    5     | fig   | 0x15 = 0001 0101 | 1 (set)   | 5 + 16 = 21               |
  |   11     | plum  | 0x6b = 0110 1011 | 0 (clear) | 11                        |
  |   13     | pear  | 0x6d = 0110 1101 | 0 (clear) | 13                        |
  |   15     | apple | 0xbf = 1011 1111 | 1 (set)   | 15 + 16 = 31              |
  +----------+-------+------------------+-----------+---------------------------+

   The new mask has ONE MORE BIT. An entry's home is its old slot number, or that + 16, depending
   on that bit of its hash (which is why the hash is stored: it is all that is needed). The entry is
   then placed at the first free slot from there.
```

Growing costs one pass over the table, and it happens each time the size doubles, so the cost per insert, averaged over many inserts, is a constant (Chapter 14 made the same argument for the `vec`).

## 17.6 Taking an entry out

Deleting is the hard part of an open-addressing table. Suppose we simply empty the slot of `kiwi` (slot 9):

```text
   slot:    8     9      10     11                lookup "date": home slot 9 ... it is EMPTY.
          +---+------+------+------+              An empty slot means "not further on".
   before |   | kiwi | date | plum |              So: "not found". WRONG: date is in slot 10.
          +---+------+------+------+
          +---+------+------+------+
   after  |   |      | date | plum |    <- the hole breaks the run
          +---+------+------+------+
```

The hole **breaks the run**: a walk that passes through the hole stops there, and everything that was placed after it by a collision is lost. Something must be done. There are two repairs.

**Tombstones.** Leave a marker in the slot: "something was here; keep walking". Lookups pass over it. It is easy to write, and `churn.asm` measures what it costs: a marker is not an empty slot, so as markers pile up, walks get longer, and the table fills with markers that hold no data. Real implementations count markers as "used" and **rebuild** the table when live entries plus markers pass the limit.

**Backward shift.** Close the hole by moving the later entries of the run back into it, so the table looks exactly as if the deleted key had never been inserted. Which entries may move? Look at each slot `j` after the hole `i`, in order, until an empty slot ends the run. The entry in `j` may move into the hole **if its home slot is not strictly between `i` and `j`**, because a lookup for it starts at its home and must still reach it. Then `j` becomes the new hole, and the scan goes on.

```text
   delete "apple" (slot 15). Homes in brackets. The table of 17.4:

   slot:    13     14    15     0      1     2
          +------+----+-------+------+------+---+
   start  | pear |    | apple | berry| grape|   |        hole = 15
          +------+----+-------+------+------+---+
            (13)        (15)   (15)    (0)

   step 1: j = 0, berry: home 15 is not between the hole (15) and j (0): it moves.   hole = 0
   step 2: j = 1, grape: home 0 is not strictly after the hole (0): it moves.         hole = 1
   step 3: j = 2 is empty: the run ends. Empty the hole.

          +------+----+-------+------+------+---+
   done   | pear |    | berry | grape|      |   |        every entry is within its walk again
          +------+----+-------+------+------+---+
```

Here is the same, from the program. After the eight inserts of §17.4, `d apple` deletes `apple`: `berry` moves back to slot 15 and `grape` to slot 0, as drawn. (The `row` numbers change too, because `d` is a swap-remove of the *rows*; §17.8.)

<!-- run: printf 'p pear 1\np apple 2\np plum 3\np fig 4\np kiwi 5\np date 6\np berry 7\np grape 8\nd apple\nt\n' | ./words | grep -v '^put' -->
```text
deleted apple (2)
slot 0: hash ac77f1d0 row 1 grape
slot 5: hash c1e49a15 row 3 fig
slot 9: hash bffdf499 row 4 kiwi
slot 10: hash d472dc59 row 5 date
slot 11: hash b6adb06b row 2 plum
slot 13: hash d01fc26d row 0 pear
slot 15: hash 27a2b5ef row 6 berry
```

And the same with `d kiwi`: `date` moves from slot 10 back to its home, slot 9, and `plum` in slot 11 stays, because slot 11 *is* its home.

<!-- run: printf 'p pear 1\np apple 2\np plum 3\np fig 4\np kiwi 5\np date 6\np berry 7\np grape 8\nd kiwi\nt\n' | ./words | grep -v '^put' -->
```text
deleted kiwi (5)
slot 0: hash 27a2b5ef row 6 berry
slot 1: hash ac77f1d0 row 4 grape
slot 5: hash c1e49a15 row 3 fig
slot 9: hash d472dc59 row 5 date
slot 11: hash b6adb06b row 2 plum
slot 13: hash d01fc26d row 0 pear
slot 15: hash 10bc2abf row 1 apple
```

This is the loop in `hmap_remove`, after the entry has been found. `r10d` is the hole, `ecx` is `j`, `r9d` is the mask. The three subtractions and the `cmp` are the "is the home between" test, written with the wrap-round `and`: `esi` is how far `j` is from its home, `edx` how far it is from the hole, and the entry may move when the first is **not less** than the second.

<!-- listing: ../../projects/ose-character-manager/lib/hash_functions.inc:377-401 -->
```asm
    mov   ecx, r10d                 # j: the slot being examined; r10d (i) is the hole
.Lhmap_remove_scan:
    inc   ecx
    and   ecx, r9d
    mov   r11, [r8 + rcx*8]
    test  r11, r11
    jz    .Lhmap_remove_clear       # the run ends: nothing more to move
    mov   edx, r11d
    and   edx, r9d                  # j's home slot
    mov   esi, ecx
    sub   esi, edx
    and   esi, r9d                  # how far j sits from its home
    mov   edx, ecx
    sub   edx, r10d
    and   edx, r9d                  # how far j is from the hole
    cmp   esi, edx
    jb    .Lhmap_remove_scan        # home is between the hole and j: moving j would put it before its home
    mov   [r8 + r10*8], r11         # move j into the hole ...
    mov   r10d, ecx                 # ... and the hole is now where j was
    jmp   .Lhmap_remove_scan
.Lhmap_remove_clear:
    mov   qword ptr [r8 + r10*8], 0
    dec   dword ptr [rdi + hmap.count]
    mov   eax, 1
    ret
```

(The three lines inside `.ifdef` are a **test control**: assemble with `HASH_CONTROL_NO_SHIFT` and the shift disappears, and the tests of this chapter must fail. They do; the Makefile checks.)

**What the tombstones cost.** [`churn.asm`](churn.asm) fills a table of 1024 slots half full (512 live keys) and then repeats 20,000 times: delete one random live key, insert a brand-new key, and look up one key that is *not* in the table, counting the slots read. In the tombstone version an insert reuses the first marker on its path, and the table is rebuilt from its live keys when live plus markers pass three quarters. Both runs use the same random numbers.

<!-- run: ./churn_0 -->
```text
deletion: tombstones
live keys:   512
tombstones:  178
empty slots: 334
a lookup of a missing key read on average 3.25 slots
the longest one read 30 slots
table rebuilds: 49
```

<!-- run: ./churn_1 -->
```text
deletion: backward shift
live keys:   512
tombstones:  0
empty slots: 512
a lookup of a missing key read on average 2.23 slots
the longest one read 21 slots
table rebuilds: 0
```

At the end the tombstone table holds 178 markers and 334 empty slots, a missing key costs **3.25** slots on average against **2.23**, the longest walk is 30 against 21, and the tombstone table had to be **rebuilt 49 times** (each time placing 512 keys again). Backward shift never rebuilds. It pays a little at every delete (a few slots examined and sometimes moved), and in return the table is always in the state it would have been in if the key had never been there. Exercise 4 turns the load up: at 75% live keys the tombstone version rebuilds on **every** round.

Not every library uses backward shift; tombstones are common in other designs. (Zig's array hash map, §17.16, uses a backward shift: I checked its source.) The point is that **deletion is a design decision**, made before the first line is written.

## 17.7 A bad hash, and what it costs

[`hashquality.asm`](hashquality.asm) inserts the 1000 keys `key0` to `key999` and draws the displacements, with the hash function chosen when it is assembled. The bar is scaled so that the longest is 40 columns. First, FNV-1a:

<!-- run: ./hashq_0 -->
```text
hash function: FNV-1a
1000 keys in 2048 slots (load 48%)
displacement  0:   732 ########################################
displacement  1:   173 ##########
displacement  2:    48 ###
displacement  3:    18 #
displacement  4:    10 #
displacement  5:    11 #
displacement  6:     5 #
displacement  7:     1 #
displacement  8:     1 #
displacement  9:     0 
displacement 10:     0 
displacement 11:     0 
displacement 12:     0 
displacement 13:     1 #
(a displacement of 15 means 15 or more)
longest displacement: 13
average displacement: 0.47
```

The distribution is what the formula predicts: most entries at displacement 0, a geometric tail. Now a **bad** hash: the sum of the bytes. It looks reasonable. It is not, because `key12` and `key21` have the same sum, and the 1000 keys have only **55 different sums** between them:

<!-- run: ./hashq_1 -->
```text
hash function: sum of the bytes
1000 keys in 2048 slots (load 48%)
displacement  0:    32 ##
displacement  1:     5 #
displacement  2:     3 #
displacement  3:     4 #
displacement  4:     0 
displacement  5:     0 
displacement  6:     0 
displacement  7:     0 
displacement  8:     0 
displacement  9:     0 
displacement 10:     0 
displacement 11:    10 #
displacement 12:    10 #
displacement 13:     0 
displacement 14:     0 
displacement 15:   936 ########################################
(a displacement of 15 means 15 or more)
longest displacement: 915
average displacement: 433.89
```

Nearly every entry is at displacement 15 *or more*, the average is **433 slots** instead of 0.47, and the longest displacement is 915 slots, almost half the table: **a table with a bad hash is a linear search with extra steps.** There is no error message. Everything works, and it is simply hundreds of times slower.

A middle case, the classic `h = h * 31 + byte` of Java's `String.hashCode`:

<!-- run: ./hashq_2 -->
```text
hash function: h * 31 + byte
1000 keys in 2048 slots (load 48%)
displacement  0:   574 ########################################
displacement  1:     3 #
displacement  2:    10 #
displacement  3:    10 #
displacement  4:     0 
displacement  5:     9 #
displacement  6:     0 
displacement  7:    46 ####
displacement  8:    83 ######
displacement  9:    34 ###
displacement 10:   128 #########
displacement 11:     7 #
displacement 12:     0 
displacement 13:     0 
displacement 14:     0 
displacement 15:    96 #######
(a displacement of 15 means 15 or more)
longest displacement: 20
average displacement: 4.53
```

Better than the sum, and still **ten times** worse than FNV-1a (an average displacement of 4.53 against 0.47), because on short digit strings its low bits repeat. A hash is something to *measure* on your keys, not something to assume.

> **Hash flooding.** A bad hash matters even more when the keys come from someone else. An attacker who knows your hash function can send a thousand keys that all collide, and your hash table becomes a linked list. This was used against web servers whose hash tables held request parameters. The defence is a hash function with a **secret random key** chosen when the program starts, so that nobody can predict collisions. Rust's `HashMap` and Python's `str` hash do this (§17.16); the price is that the iteration order changes from run to run. A program that wants repeatable order, as the tests of this chapter do, must choose its hash and say so.

## 17.8 The table is only an index

Here is the part of the design that comes from Chapter 16. The table does not hold keys or values: it holds **row numbers**. The keys live in one column, the values in another, and the table says *which row* has a key:

```text
   keys column (33 bytes a row)   vals column (4 bytes a row)   the hash table (only an INDEX)
  +------------------------+     +-------+                     +----------------------------------+
  | row 0:  pear           |     | row 0 |  5                  | slot 13: { hash d01fc26d, row 0 }|
  | row 1:  apple          |     | row 1 |  9                  | slot 15: { hash 10bc2abf, row 1 }|
  | row 2:  plum           |     | row 2 |  8                  | slot 11: { hash b6adb06b, row 2 }|
  +------------------------+     +-------+                     +----------------------------------+
     the keys never move; the table reads one of them only when a stored hash matches
     (the slots really hold row + 1, 17.3; the rows are drawn plain here)
```

Three things follow.

**A set is the keys column; a map is the keys column and a values column.** The table is the same. `words.asm` is a map (it has `vals`); `challenge-dedupe.asm` (the independent challenge) is a set.

**Lookup reads little.** A slot is eight bytes, so a cache line holds eight of them, and a lookup walks one or two lines of slots and then reads one 33-byte key: a few cache lines of the table, one of the column, instead of the whole column that the linear search reads. (One honest detail: the allocator of Chapter 14 puts a 16-byte header before every block, so the slot array starts 16 bytes after a page boundary and a run of eight slots can straddle two lines. A production table aligns its slot array to 64 bytes.)

**The index is a second copy of the layout.** It names *rows*, and rows move. Every operation that moves a row must tell the index, or the index lies. `words.asm`'s `d` command removes by **swap-remove** (Chapter 16): the last row moves into the hole. Three things must happen, in this order:

```text
   d apple: a swap-remove deletes row 1; the LAST row (plum, row 2) moves into the hole.

   before                                        after
  +-----+-------+------------------+          +-----+-------+------------------+
  | row | key   | its slot         |          | row | key   | its slot         |
  +-----+-------+------------------+          +-----+-------+------------------+
  |  0  | pear  | { pear , row 0 } |          |  0  | pear  | { pear , row 0 } |
  |  1  | apple | { apple, row 1 } |   ---->  |  1  | plum  | { plum , row 1 } |
  |  2  | plum  | { plum , row 2 } |          +-----+-------+------------------+
  +-----+-------+------------------+
   what the index must hear, in this order:
     1. hmap_remove(hash(apple), row 1)         apple's slot goes
     2. (the columns copy plum into row 1)
     3. hmap_retarget(hash(plum), 2, 1)         plum's slot now says row 1: one slot changed
```

This is the code, in `delete_word` of `words.asm`. First the lookup of the row and the removal of its slot from the index (step 1), then the move of the last row (step 2) and the retarget (step 3):

<!-- listing: words.asm:266-276 -->
```asm
    mov   rdi, rbx
    mov   rsi, r12
    call  hash_fnv1a
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, r13d
    call  hmap_remove               # 1. the removed row's entry leaves the index
    mov   r14d, [rip + keys + vec.len]
    dec   r14d                      # the last row
    cmp   r13d, r14d
    je    .Ldelete_word_pop         # removing the last row: nothing moves
```

<!-- listing: words.asm:297-313 -->
```asm
    mov   rdi, rax                  # 2. the last row's key moves into the hole ...
    lea   rsi, [rsp]
    mov   ecx, ENTRY
    cld
    rep movsb
    mov   rdi, offset vals
    mov   esi, r13d
    call  vec_get
    mov   edx, [rsp + 44]
    mov   [rax], edx                # ... and its value
    mov   rdi, offset h
    mov   esi, [rsp + 40]
    mov   edx, r14d
    mov   ecx, r13d
.ifndef WORDS_CONTROL_NO_RETARGET   # (test control: leave this call out and the tests must fail; see the Makefile)
    call  hmap_retarget             # 3. the moved entry's slot now says "row r13"
.endif
```

Leave out step 3 and the fuzz test fails at once (the Makefile builds exactly that program as `words_noretarget` and requires the failure). That is **the broken program of this chapter**, §17.13.

The three lines `.ifndef WORDS_CONTROL_NO_RETARGET` ... `.endif` are the test control again. The line that matters is `call hmap_retarget`.

**An ordered remove costs more.** A swap-remove moves *one* row and changes *one* slot. If the order of the rows matters (the OSE party's order is what the user sees, and undo puts a character back where it was), the columns slide down and **every** later row changes its number. The index must say so: `hmap_shift(from, -1)` adds -1 to the row of every slot whose row is `from` or more, in **one pass over all the slots** (8 bytes each, so eight per cache line), and an insert in the middle does the same with +1.

```text
  +-------+-----+-----+-----+-----+      remove row 1      +-------+-----+-----+-----+
  | rows  |  0  |  1  |  2  |  3  |      and KEEP THE      | rows  |  0  |  1  |  2  |
  | keys  |  a  |  b  |  c  |  d  |      ORDER           ->| keys  |  a  |  c  |  d  |
  | slots | a:0 | b:1 | c:2 | d:3 |                        | slots | a:0 | c:1 | d:2 |
  +-------+-----+-----+-----+-----+                        +-------+-----+-----+-----+
   hmap_remove(hash(b), 1); then hmap_shift(from 2, delta -1):
   every slot whose row is 2 or more has 1 taken from its row (one pass over the table)
```

A swap-remove is O(1) for the index; an ordered remove is a pass over the whole table. That is the price of order, and it is why Zig's `ArrayHashMap` offers both `swapRemove` and `orderedRemove` and documents that the second is slower (§17.16). Exercise 6 writes the ordered remove for `words.asm`.

## 17.9 Is it faster?

You saw the counts in §17.1. The cache-line view of Chapter 16 explains them. A linear search over the name column reads 33 bytes per name, so 5000 names are 165,000 bytes, about 2,600 cache lines for a search that goes to the end (and about half that for the average hit). The hash lookup reads, on average, 1.7 slots (a line or two of the slot array) and one name (a line), a handful of lines for any size of party. And because a slot stores the hash, a collision costs a comparison of two 32-bit numbers, not a comparison of two strings: in the whole benchmark the stored hash matched a *different* key **zero** times, so the key function was called exactly as often as there were lookups (5000). <!-- expect: ./bench => the stored hash matched a different key 0 times -->

```text
   a search that goes to the end of the name column        a hash lookup
  +-------------------------------------------------+     +----------------+  +--------------+
  | name 0 | name 1 | ...  5000 names, 33 bytes each |     | 1 to 2 slots   |  | ONE name     |
  +-------------------------------------------------+     | (8 bytes each) |  | (33 bytes)   |
      about 2,600 cache lines read                         +----------------+  +--------------+
                                                             a few cache lines, however many names
```

The hash table is faster *for lookups by key*. It is slower to build (hashing, a slot to write, sometimes a growth), it takes more memory, and it does nothing for the questions the columns already answer well, such as "the total of everyone's hit points" (a pass over one column, Chapter 16). Which structure is right depends on **what the program asks**, which is where Chapter 16 began.

## 17.10 OSE milestone: a name index for the party

The stage [`ch17-hashindex`](../../projects/ose-character-manager/ch17-hashindex/) is the finished Chapter 16 program (the party as columns) with a hash index on the names. Finding a character by name (`6`, and the first step of `r`) asks the index instead of scanning the name column. Everything else is untouched, and the program has one new command, `x`, which prints the index's statistics and checks it.

The index lives in `index.inc` in the stage. It uses the library (`lib/hash.inc`) and adds the glue the party needs: `name_eq` (the key comparison, which folds A to Z as the old search did) and the functions that keep the index true. Every place that changes which name is in which row calls one of them:

```text
  +-------------+------------------------------+------------------------------------------+
  | command     | what changes in the party    | what the index does                      |
  +-------------+------------------------------+------------------------------------------+
  | start-up    | four characters pushed       | index_add_row, four times                |
  | 7 add       | push at the end (last row)   | reserve a slot first; index_add_row      |
  | r remove    | ordered remove of row i      | index_drop_row: remove (hash, i), then   |
  |             |                              |   rows > i get -1                        |
  | u undo      | insert at row i; rows >= i   | reserve first; index_open_row: rows >= i |
  |             |   move up one                |   get +1, then add the new entry         |
  | 3 rename    | the name in row `current`    | remove (old hash, row), add (new hash)   |
  | other       | nothing about names          | nothing                                  |
  +-------------+------------------------------+------------------------------------------+
```

Two details. **Reserve first.** An insert into the index can need to grow the table, and growing can run out of memory. The program follows the rule of Chapter 10, *validate, then commit*: it makes room in the index **before** it changes the party, so nothing can fail half way. **The lowest row wins.** Names do not have to be unique (the program lets you add two `Isolde Verrane`), and Chapter 16's linear search answered the *first* one. The index answers the same: `hmap_find_min` keeps walking to the end of the run and returns the lowest row among the equal keys. That costs a few more slots, which `x` shows. Equal keys have equal hashes, so duplicates always collide with each other.

The new command, on the starting party of four, after one lookup:

<!-- run: printf '6\nisolde verrane\nx\nq\n' | ../../projects/ose-character-manager/ch17-hashindex/character | sed -n '/^> Name index/,/^Index check/p' -->
```text
> Name index: 4 entries in 16 slots (load 25%)
Longest probe (slots read): 1
Last find (slots read, names compared): 4, 1
Index check: consistent
```

Four entries in 16 slots, none displaced (the longest probe is one slot), and the last lookup read **4** slots and compared **one** name. The names sit in slots 1, 8, 9, and 10; `isolde verrane` has its home slot 8 and matched at once, but `hmap_find_min` goes on to the end of the run (slots 9 and 10 hold other names, slot 11 is empty) because a duplicate with a lower row might be further on. Now add a second `Isolde Verrane`, look her up, remove her by name, and undo:

<!-- run: printf '7\nIsolde Verrane\n6\nisolde verrane\nx\nr\nisolde verrane\nx\nu\nx\nq\n' | ../../projects/ose-character-manager/ch17-hashindex/character | grep -A3 '^> Name index' -->
```text
> Name index: 5 entries in 16 slots (load 31%)
Longest probe (slots read): 4
Last find (slots read, names compared): 5, 2
Index check: consistent
--
> Name index: 4 entries in 16 slots (load 25%)
Longest probe (slots read): 1
Last find (slots read, names compared): 5, 2
Index check: consistent
--
> Name index: 5 entries in 16 slots (load 31%)
Longest probe (slots read): 4
Last find (slots read, names compared): 5, 2
Index check: consistent
```

With the twin added, the index has 5 entries and the longest probe is 4: the twin has the same hash as the original (home slot 8), so it sits three slots past it, in slot 11. After `r isolde verrane` (which removes the **lowest** row, the original, row 1) the party has 4 characters and the twin has moved down from row 4 to row 3: the index shifted its row. After `u` the original is back at row 1 and the twin at row 4: the index shifted again. At every step `Index check: consistent`.

`x` runs `index_check`, which verifies the index **from scratch**: the table holds as many entries as the party has rows; every row has its entry (`hmap_retarget` to the same row finds it and changes nothing); and a search for each row's name answers that row or a lower one. The tests of the stage use it:

- **32 session tests** (<!-- expect: ls ../../projects/ose-character-manager/ch17-hashindex/tests/*.in | wc -l => 32 -->the 27 of Chapter 16, whose expected output is **identical** to Chapter 16's except for the one new line of the menu, and five new ones for the index: statistics, duplicates, remove and undo, rename, and growth past 12 names), plus the fuzz test of Chapter 16 and the unit test of the party library.
- **A differential fuzz test** (`fuzz_index.py`): ten random sessions of 300 commands (adds with duplicate and differently-cased names, removals, undo, finds, renames) are run through this stage and through the Chapter 16 program, and the outputs must be **byte for byte the same**. Then the same sessions with an `x` after every command: all 301 index checks per session must say `consistent`.
- **A control**: `character_indexbug` is the stage built without the shift after a removal. The same sessions must **fail** for it (they fail in all ten).

One line of output needs an honest note. The old program said `Looked at 2 of 4 characters.` after a search, counting the names the linear scan compared. The index does not compare four names; it compares one. To keep Chapter 16's output (and so the proof that nothing else changed) the stage prints what the linear search *would* have counted: the row plus one if found, the party size if not. **That number is now a fiction**, kept so that the tests can prove the refactoring changed nothing. The real cost is on the line `Last find (slots read, names compared)` that `x` prints.

## 17.11 Guided exercises

Solutions are in [`exercises/solutions/ch17/`](../../exercises/solutions/ch17/); try the exercise first.

1. **Hash by hand.** Compute FNV-1a of the one-letter word `a` by hand: start from `0x811c9dc5`, XOR in `0x61`, multiply by `0x01000193` (use `h * 0x01000193 = (h << 24) + h * 0x193`, all modulo 2^32). What is its home slot in a table of 16 slots? In 32? In 256? Check with `printf 'p a 1\nt\n' | ./words`.
2. **Half full.** Change `hmap_reserve` so that the table grows when it would be more than **half** full instead of three quarters. Assemble `hashquality.asm` with `--defsym N=1500` against the original library and against yours. Predict first: how many slots does each use, and what happens to the average displacement?
3. **How many slots?** Make `g WORD` in `words.asm` print the number of slots the lookup read: `pear = 5 (slots read: 1)`. `hmap_find` already returns the count in `edx`. Predict, for the table of §17.4, which of the eight words need more than one slot.
4. **Churn, heavier.** Predict first, then run `churn.asm` for both modes with `--defsym LIVE=640` and `--defsym LIVE=768` (a load of 62% and 75%). What happens to the number of rebuilds in the tombstone version at 75%, and why?
5. **Names are not case sensitive.** Make `words.asm` treat `Apple`, `aPPLE`, and `APPLE` as one key, as the party does. Which two places must change, and what goes wrong if you change only one? Test with `e[m` and `E{M`: they must **not** be the same key (why would a careless fold make them equal?).
6. **Keep the order.** Add a command `o WORD` to `words.asm` that deletes a word and **keeps the order** of the other rows (`d` stays a swap-remove). Which library function tells the index that the later rows moved? Check with `k` and with lookups after many deletions.

## 17.12 Independent challenge

**Print each line once.** Write `dedupe`: read lines from standard input and print each line the **first** time it appears, then a final line `-- N lines, M distinct`. (The shell does it with `awk '!seen[$0]++'`.) Keep the lines in a column (a pool of bytes and a vec of `{offset, length}` entries) and use the hash table as an **index** of rows. Careful: the pool is a `vec` of bytes and **moves** when it grows, so the key comparison must find a line by its *offset* each time (an index, not a pointer, Chapter 16). Lines longer than 100 bytes may be cut to their first 100. Test it against Python's own `set` on random inputs of thousands of lines, and include the empty line and a last line with no newline.

## 17.13 Broken program

[`debugging/broken/17-hash-moved-slot/`](../../debugging/broken/17-hash-moved-slot/) is `words.asm` with one change. It builds and runs. Type these six lines:

```text
p a 1
p b 2
p c 3
d a
g c
```

The first four behave, and the last one prints `c = ` and dies with a segmentation fault. `c` was never touched. Find out why with the debugger: what row did the lookup return, how many rows are there, and what does the slot of `c` say? Write down the root cause before you read the solution. The clue is §17.8.

## 17.14 Documentation exercise

1. `man 3 hsearch` documents the hash table that POSIX offers C programs. How many tables can exist at once? Can the table grow? Can an entry be deleted? Which of §17.6's problems does the last answer avoid?
2. In the Intel SDM, read the entry for `IMUL`, in particular the three-operand form `imul r32, r/m32, imm32` that FNV-1a uses. Where does the product go, which bits are kept, and what do `CF` and `OF` say? Does FNV-1a care?
3. Rust's standard library documents the default hasher of `HashMap`. What attack is it designed against, and what did you observe about the iteration order that comes from it (§17.16)?
4. In your Zig installation, open `lib/std/array_hash_map.zig` and find `removeSlot`. Compare it with `hmap_remove`: what does each do with the entries after the hole, and how does each decide whether one may move?

## 17.15 Summary

- A **hash table** computes where an entry lives from the key: a **hash function** turns the key into a number, the low bits choose a **slot**. **FNV-1a**: XOR a byte in, multiply by a prime, repeat. The hash must be deterministic and should mix every input bit into the low bits.
- A power-of-two number of slots makes `hash AND (slots - 1)` the slot. A slot here is 8 bytes, **hash and row + 1**, and an all-zero slot is empty.
- **Collisions** are certain. **Linear probing** puts an entry in the next free slot; a lookup walks until it finds the key or an empty slot. Comparing the **stored hash** first means a key is read only when it probably matches.
- **Load factor**: a lookup costs about `(1 + 1/(1-a))/2` slots for a hit and `(1 + 1/(1-a)^2)/2` for a miss. Grow before three quarters full; growing places every entry again from its **stored** hash (no key is read).
- **Deleting** leaves a hole that breaks probe runs. **Backward shift** moves later entries of the run into the hole (an entry may move unless its home is strictly after the hole); **tombstones** leave a marker, and measured (20,000 rounds at half full): 3.25 slots per missing-key lookup and 49 rebuilds, against 2.23 and none.
- A **bad hash** is invisible and ruinous: the sum of the bytes averaged 433 slots of displacement against 0.47 for FNV-1a. Where keys come from strangers, use a keyed hash (hash flooding).
- The table is only an **index**: keys and values live in **columns**, the table holds **row numbers**. A **set** is a keys column, a **map** adds a values column. A **swap-remove** changes one slot (`hmap_retarget`); an **ordered remove** changes the row of every later entry (`hmap_shift`, one pass over the table).
- An index is a second copy of the layout and goes **stale** when rows move. Change rows from one function that also updates the index, **reserve** room before committing, and test with a check that rebuilds the truth (`x`, `index_check`) and a fuzz test against the program it replaces.
- On 5000 names a lookup took about 1.7 slots and one key comparison, against 2,500.5 names on average for the linear search.

## 17.16 Transfer

*Checked:* the results below come from the `ch17` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make -f ch17.mk ch17` there; `make test` here compares the whole output with [`ch17.expected`](../../../reference/language-checks/ch17.expected)); tested with GCC 15.2, rustc 1.98.1, Zig 0.17.1, and Python 3.14.4, the compiled programs built with optimization on. Lines that depend on chance are not quoted.

**C** has no hash table in its standard library worth the name. The one POSIX provides, `hsearch(3)`, has **one** table, a size fixed when you create it, and no way to delete an entry (that was the answer to the first question of §17.14). A C programmer writes the table, and `ch17_hash.c` does it with this chapter's design: FNV-1a, a power-of-two number of 8-byte slots, linear probing, growth at three quarters. It inserted the same 1000 keys and printed the same statistics as `hashquality.asm`: <!-- expect: cat ../../../reference/language-checks/ch17.expected => 1000 keys in 2048 slots, longest displacement 13, average displacement 0.47 -->`1000 keys in 2048 slots, longest displacement 13, average displacement 0.47`, so the C table and the assembly table are, slot for slot, the same table. Its FNV-1a of `foobar` is <!-- expect: cat ../../../reference/language-checks/ch17.expected => 0xbf9cf968 -->0xbf9cf968.

**Rust**'s `HashMap` is randomly keyed by default (SipHash 1-3, the defence of §17.7): <!-- expect: cat ../../../reference/language-checks/ch17.expected => iterate in the same order: false -->two maps built from the same ten keys printed `iterate in the same order: false`. Plugging in a `Hasher` that does what §17.2's loop does (twelve lines) made the order repeatable, and the standard table is allowed to be 7/8 full: its capacity went <!-- expect: cat ../../../reference/language-checks/ch17.expected => [3, 7, 14, 28, 56, 112, 224] -->`[3, 7, 14, 28, 56, 112, 224]` while inserting 200 keys (3 of 4 slots, then 7 of 8, 14 of 16, 28 of 32 ...). It is a "Swiss table": one byte of control information per slot (from its documentation: a few bits of the hash) lets a lookup reject most slots without reading a key, the same idea as comparing the stored hash. `Vec::swap_remove`, which `Vec<Character>` uses, is §16.6's swap-remove; a `HashMap<K, usize>` that indexes into such a `Vec` has the problem of §17.8.

**Zig** says in its standard library what this chapter says in prose. `std.StringHashMap` is an open-addressing table with a fixed hash (repeatable order, not insertion order). `std.StringArrayHashMap` is the **data-oriented** one: it keeps keys and values in arrays, in insertion order (a structure of arrays, §16.4), and a separate **index** of positions. Ten keys came back in insertion order, <!-- expect: cat ../../../reference/language-checks/ch17.expected => pear apple plum fig cherry kiwi lime date mango olive -->`pear apple plum fig cherry kiwi lime date mango olive`, and after `swapRemove("pear")` the last key was in pear's place, <!-- expect: cat ../../../reference/language-checks/ch17.expected => olive apple plum fig cherry kiwi lime date mango -->`olive apple plum fig cherry kiwi lime date mango`: §17.8's swap-remove, with the `retarget` done for you. After `orderedRemove("apple")` every later key moved down, and the map fixed the stored position of each (it looks up each moved entry, so the cost is proportional to the number of entries after the hole). In its source, `removeSlot` does the **backward shift** of §17.6, and each slot also stores its **distance from home** (this layout is called Robin Hood hashing, which this chapter does not use). Its default maximum load <!-- expect: cat ../../../reference/language-checks/ch17.expected => is 80% -->is 80%.

**Python**'s `dict` has been **insertion ordered** since version 3.7: <!-- expect: cat ../../../reference/language-checks/ch17.expected => ['pear', 'apple', 'plum', 'fig', 'cherry'] -->`['pear', 'apple', 'plum', 'fig', 'cherry']`, and after deleting `apple` and adding `kiwi`, `kiwi` went **last**: nothing was shifted into the hole. That is the structure of this chapter from the other direction: a compact array of entries in insertion order, and a small index into it (as I understand the CPython design; I did not read its source). Its memory grew when it held <!-- expect: cat ../../../reference/language-checks/ch17.expected => [1, 6, 11, 22, 43, 86, 171] -->`[1, 6, 11, 22, 43, 86, 171]` entries, so it resizes at about two thirds full. The `hash()` of a string is **randomized per process** (the hash flooding defence): the output says <!-- expect: cat ../../../reference/language-checks/ch17.expected => gave 3 different values -->`gave 3 different values` for the same string in three processes with different seeds, while the hash of a small integer is the integer itself, and `hash(-1)` is `-2` because `-1` is reserved.

The pattern across languages: a hash table is **not** one design. C leaves it to you; Rust makes it safe and randomized; Zig offers both an unordered table and an **array hash map** that is a column plus an index; Python keeps insertion order. In assembly you choose each of those decisions (the slot layout, where the keys live, how to delete, what to do when a row moves), which is the reason a book about assembly is a good place to understand why the others are as they are.

**OSE milestone:** the stage `ch17-hashindex` (above): a name index on the party, 32 session tests plus the fuzz tests and the control, and `x` to look at it. The finished program of Chapter 26 keeps this index too (with one addition, which belongs there: a load builds the new party's index beside the old one and swaps both in, so that a file that cannot be loaded changes neither). Four characters do not need an index, which is §16.7's point; it is there because the cost of keeping one true is the lesson. The independent challenge of Chapter 26 is where the whole party goes fully columnar.
