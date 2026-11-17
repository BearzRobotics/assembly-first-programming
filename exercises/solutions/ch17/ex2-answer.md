# Chapter 17, exercise 2: half full (SPOILER)

The change is in `hmap_reserve` (`ex2-half-load/hash_functions.inc`): the test "does `needed` fit?" was `needed * 4 <= slots * 3`, and is now `needed * 2 <= slots`. Put the directory **before** the library on the include path, so that `hash.inc` finds your copy: `llvm-mc ... -I ex2-half-load -I ../../../projects/ose-character-manager/lib`.

With `--defsym N=1500` (`check_ch17.py` runs both):

| growth limit | slots for 1500 keys | load | average displacement | longest displacement |
|---|---|---|---|---|
| three quarters (the library) | 2048 | 73% | 1.13 | 66 |
| one half | 4096 | 36% | 0.19 | 6 |

Prediction: 1500 keys need `1500 * 4 = 6000 <= 3 * 2048 = 6144` slots-worth under the three-quarters rule, so 2048 is enough; under the half rule they need `1500 * 2 = 3000 > 2048`, so the table doubles to 4096. At a load of 73.2% the textbook formula (`knuth.py`) says a hit reads `(1 + 1/(1-0.732))/2 = 2.37` slots, 1.37 beyond the first: the measured average displacement of 1.13 is a little better; at 36.6% it says 0.29 beyond the first slot against 0.19 measured. The price of the half rule is memory: the table is twice as big (32 KiB instead of 16 KiB for these slots).
