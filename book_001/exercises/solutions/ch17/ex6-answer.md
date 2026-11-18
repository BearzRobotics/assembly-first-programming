# Chapter 17, exercise 6: keep the order (SPOILER)

`ex6-words-ordered.asm` adds `o WORD`. The three steps, in this order:

1. `hmap_remove(hash, row)`: the removed row's slot leaves the index.
2. `hmap_shift(index, row + 1, -1)`: every slot whose row is `row + 1` or more has 1 taken from its row (one pass over all the slots).
3. `vec_remove` on `keys` and on `vals`: both columns slide down.

`hmap_shift` is the library function that tells the index "the later rows moved". `d` stays a swap-remove (`hmap_retarget`, one slot). The two commands can be mixed freely: `check_ch17.py` runs 3000 random commands of both against a model, and then looks up every remaining key to prove the index is still right. Cost: `d` changes one slot, `o` reads every slot (8 bytes each, so 8 per cache line) however few rows came after the removed one.
