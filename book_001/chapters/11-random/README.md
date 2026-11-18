# Chapter 11 — Randomness and Dice

**Prerequisites:** Chapters 7, 9, and 10 (arrays, the calling convention, validated input).

**By the end of this chapter you can:**
- Ask the operating system for random bytes, and explain what a pseudo-random generator adds.
- Explain *modulo bias*, show it with arithmetic, and remove it with rejection sampling.
- Roll `NdS` dice (3d6, d20, …) with a generator that is fair and repeatable.
- Use a fixed seed to make a random program testable.
- Complete OSE **Checkpoint C**: roll ability scores with 3d6, in order.

## 11.1 What is "random" to a computer?

A CPU is deterministic: the same instructions on the same data always give the same answer. "Random" numbers therefore come from one of two places:

1. **Physical unpredictability.** The operating system collects unpredictable events (timing of interrupts, hardware noise) and turns them into random bytes. Modern CPUs also have an instruction for it (`rdrand`).
2. **A pseudo-random number generator (PRNG).** A formula that takes a small *state*, scrambles it, and produces numbers that *look* random. Start it from the same state (the *seed*) and you get the **same sequence every time**.

Neither is better in general; they solve different problems. Sources of physical randomness are slow and cannot be repeated. A PRNG is fast and repeatable (excellent for tests and replays), but if someone learns its state they can predict every future number, so an ordinary PRNG must never protect a secret.

The Linux manual recommends combining them for games and simulations:

> "Instead, use the interfaces described in this page to obtain a small amount of data to seed a user-space pseudorandom number generator for use by such applications." — `man 7 random`, section *Monte Carlo and other probabilistic sampling applications* ([random(7)](https://man7.org/linux/man-pages/man7/random.7.html)).

That is our design: a few bytes from the kernel seed a fast generator, and the generator rolls the dice.

## 11.2 Randomness from the system

> **Cheat sheet.** Appendix D §D.2 (`getrandom` and the other system calls with their numbers).

> **Look it up.** `man 2 getrandom` ([getrandom(2)](https://man7.org/linux/man-pages/man2/getrandom.2.html)); the number is in `/usr/include/x86_64-linux-gnu/asm/unistd_64.h` (`grep -w __NR_getrandom`: **318**). Overview and advice on which source to use: [random(7)](https://man7.org/linux/man-pages/man7/random.7.html); the devices `/dev/urandom` and `/dev/random`: [random(4)](https://man7.org/linux/man-pages/man4/random.4.html). For `rdrand`: [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2 *RDRAND—Read Random Number* and Vol. 1 §7.3.17 *Random Number Generator Instructions*.

`getrandom(buf, size, flags)` is a system call like `write` and `read`: system call number in `rax`, arguments in `rdi`, `rsi`, `rdx`. With `flags = 0` it draws from the same source as `/dev/urandom`, which is what `random(7)` recommends ("Unless you are doing long-term key generation … you probably shouldn't" use the other source). The manual also guarantees that once the kernel's pool is initialized, "reads of up to 256 bytes will always return as many bytes as requested", so asking for 8 or 12 bytes needs no retry loop (a request for *large* buffers could return fewer bytes, which is why a check on `rax` still matters).

File: [`random.asm`](random.asm). It gets three 32-bit numbers from `getrandom` and three from `rdrand`:

```gas
    mov   eax, 318              # getrandom(buf, 12, 0)
    mov   rdi, offset buf
    mov   esi, 12
    xor   edx, edx
    syscall                     # rax = 12 on success, a negative error number otherwise
    ...
.L_start_try:
    rdrand eax                  # CF = 1: eax holds a random value;  CF = 0: not available right now
    jc    .L_start_got
    dec   r13d
    jnz   .L_start_try          # at most 10 attempts
```

```console
$ ./random
getrandom (system call 318), three 32-bit values:
  2199946392
  1878741768
  3238790406
rdrand (a CPU instruction), three 32-bit values:
  ...
```

Every run prints different numbers. (Yours will, too; I ran it more than once and they differed.)

The character manager asks for its seed in exactly one call at startup, and `strace` shows it (your bytes will differ; the `8` and the `0` will not):

```console
$ printf 'q\n' | strace -e trace=getrandom ./character
getrandom("\x62\xb4\xe9\x5e\x4b\x32\x1d\xca", 8, 0) = 8
+++ exited with 0 +++
```

There it is: 8 bytes requested, flags 0, 8 returned. Every number after that comes from the generator: the program never asks the system for randomness again.

**`rdrand` is not like other instructions: it can fail.** The Intel manual says the carry flag tells you: `CF = 1` means the register holds a valid random value; `CF = 0` means no value was available, so "software … is expected to loop and retry", and "a retry limit should be employed to prevent a hard failure". The program above does exactly that. This is the Chapter 5 flags idea again, but now the flag reports success or failure of the *instruction*.

Two warnings. First, not every CPU (and not every virtual machine) has `rdrand`; the program must check `CPUID.01H:ECX.RDRAND[30]` first. The demo skips that check because the CPU it was written on has the instruction. On a CPU without it, executing `rdrand` crashes the program with an "illegal instruction" error. (The `cpuid` instruction is outside this chapter; the documentation exercise has you find it.) Second, `getrandom` works everywhere on Linux, which is why the OSE manager uses it, and the kernel already mixes in CPU randomness where it exists.

## 11.3 A pseudo-random generator

File: [`lib/random.inc`](../../projects/ose-character-manager/lib/random.inc). The generator is **xorshift64\***: a 64-bit state, three shift-and-exclusive-or steps, then a multiplication.

<!-- listing: ../../projects/ose-character-manager/lib/random_functions.inc:68-83 -->
```gas
rng_next32:
    mov   rax, [rip + rng_state]
    mov   rdx, rax
    shr   rdx, 12
    xor   rax, rdx
    mov   rdx, rax
    shl   rdx, 25
    xor   rax, rdx
    mov   rdx, rax
    shr   rdx, 27
    xor   rax, rdx
    mov   [rip + rng_state], rax    # the new state
    mov   rdx, 0x2545F4914F6CDD1D
    imul  rax, rdx
    shr   rax, 32                   # the output is the HIGH 32 bits (they are the best mixed)
    ret
```

The shifts (12, 25, 27) and the multiplier `0x2545F4914F6CDD1D` (decimal 2685821657736338717) are the generator called "A1 (12, 25, 27) · M32" in Vigna's paper ([An experimental exploration of Marsaglia's xorshift generators, scrambled](https://arxiv.org/abs/1402.6246)); I checked both numbers against the paper. The original xorshift idea is Marsaglia's ([Xorshift RNGs](https://www.jstatsoft.org/article/view/v008i14)). The paper notes that the quality of such generators "can vary wildly from the low to the high bits", which is why we output the **high** 32 bits.

Two properties to know:

- **The state must never be 0.** Shifts and exclusive-ORs of zero are zero, so a zero state produces zeros forever (see §11.8).
- It is **fast and repeatable but not secret**. Do not use it for passwords or keys.

**Seeding.** `rng_seed_system` fills the state from `getrandom`. `rng_seed(n)` sets it from a number using the SplitMix64 mixing steps (constants and shifts as in Vigna's published [`splitmix64.c`](https://prng.di.unimi.it/splitmix64.c)), so that seeds 1, 2, 3 give unrelated sequences instead of nearly identical ones, and a result of 0 is replaced by 1.

## 11.4 From random bits to a fair die

Now we need a number from 0 to 5 (a d6) from a random 32-bit value. The obvious method is `value mod 6`. It is slightly **unfair**.

A byte has 256 values, and 256 = 6 × 42 + 4. Divide the values among six results: each gets 42, and four values are left over, which go to results 0, 1, 2, and 3. Those four results come up slightly more often. File: [`bias.asm`](bias.asm) counts it exactly. No randomness is needed: if each byte value is equally likely, these counts *are* the odds.

<!-- run: ./bias -->
```console
$ ./bias
byte mod 6, over all 256 byte values:
  result 0: 43
  result 1: 43
  result 2: 43
  result 3: 43
  result 4: 42
  result 5: 42
byte mod 6, but only bytes below 252 (a multiple of 6) accepted:
  result 0: 42
  result 1: 42
  result 2: 42
  result 3: 42
  result 4: 42
  result 5: 42
```

Results 0–3 are 43/42 = 2.4% more likely than 4 and 5. That is **modulo bias**. For 32-bit values the effect is far smaller (2³² = 6 × 715,827,882 + 4, so four results get one extra value out of about 716 million, a relative bias of roughly 1 in 10⁹), but it is not zero, and it grows when `n` is large relative to the range: for `n` just over 2³¹, `mod` makes the lowest results *twice* as likely as the others.

**The fix is rejection sampling.** Throw away the leftover values and draw again. Only the largest multiple of `n` that fits is used. This is the method of `rng_uniform`:

<!-- listing: ../../projects/ose-character-manager/lib/random_functions.inc:95-105 -->
```gas
    mov   eax, ebx
    neg   eax                       # 2^32 - n  (as an unsigned 32-bit number)
    xor   edx, edx
    div   ebx                       # edx = (2^32 - n) mod n = 2^32 mod n
    mov   r12d, edx                 # r12 = threshold: draws below it are rejected
.Lrng_uniform_again:
    call  rng_next32
    cmp   eax, r12d
    jb    .Lrng_uniform_again       # too low: draw again
    xor   edx, edx
    div   ebx                       # edx = eax mod n
```

Rejecting draws below `2^32 mod n` leaves exactly a multiple of `n` values, so every result is equally likely. The expected number of draws is barely above 1 for small `n`. The technique is described in Lemire's paper ([Fast Random Integer Generation in an Interval](https://arxiv.org/abs/1805.10941)), whose abstract describes a method that "avoids integer divisions with high probability" and notes that popular language libraries include a ranged generator for this reason. Ours favors being easy to read over being fast.

Note `neg eax` computes `2³² − n` for free: in 32-bit arithmetic, negating is subtracting from 2³² (Chapter 3's two's complement again).

### How I tested it

A random-number function is hard to test by eye, so I tested it against an **independent model**: the same algorithm written separately in Python (which has unbounded integers, so the 64-bit wraparound is done explicitly with a mask). Then I compared results exactly, because both are deterministic:

- `uniform_test` prints five values of `rng_uniform(n)` for n = 1, 2, 3, 6, 100, 2147483649, 4294967295 and 0 after `rng_seed(7)`. The expected output file comes from the **Python model**, not from the assembly, and `diff` shows no difference. The value 2147483649 (2³¹ + 1) has a rejection threshold of 2147483647, so it throws away almost exactly half of all draws; that exercises the rejection path hard. The value 4294967295 has a threshold of just 1, so it rejects only the single draw 0. And n = 0 returns 0.
- The 3d6 histogram below (64,800 dice) is identical, count for count, between the two.

Statistical tests of the *quality* of a generator are a field of their own; what these tests establish is that the assembly implements the intended algorithm, and the published generator has been analysed by its author.

## 11.5 Rolling dice

`roll_dice(count, sides)` rolls `count` dice of `sides` sides and returns the sum, i.e. the "3d6" of tabletop games:

<!-- listing: ../../projects/ose-character-manager/lib/random_functions.inc:124-132 -->
```gas
.Lroll_dice_next:
    test  ebx, ebx
    jz    .Lroll_dice_done
    mov   edi, r12d
    call  rng_uniform               # 0 .. sides-1
    inc   eax                       # 1 .. sides
    add   r13d, eax
    dec   ebx
    jmp   .Lroll_dice_next
```

Note `inc eax`: `rng_uniform` returns `0 … n−1`, and a die shows `1 … n`. That off-by-one is the same boundary error as in Chapters 6 and 7, so it is worth writing down.

### Does 3d6 look the way theory says?

With three dice there are 6 × 6 × 6 = 216 equally likely outcomes. Only one gives a sum of 3 (1+1+1), three give 4, and so on, peaking at 27 outcomes for sums of 10 and 11. File: [`histogram.asm`](histogram.asm) rolls 21,600 times (216 × 100), so each sum is expected `ways × 100` times:

<!-- run: ./histogram -->
```console
$ ./histogram
sum  observed  expected
 3        97       100  #
 4       303       300  ######
 5       608       600  ############
 6       981      1000  ###################
 7      1561      1500  ###############################
 8      2097      2100  #########################################
 9      2485      2500  #################################################
10      2697      2700  #####################################################
11      2712      2700  ######################################################
12      2557      2500  ###################################################
13      2014      2100  ########################################
14      1486      1500  #############################
15       986      1000  ###################
16       613       600  ############
17       304       300  ######
18        99       100  #
```

The observed counts hug the predictions, and the bell shape emerges: sums in the middle are far more likely than the extremes. That shape is why 3d6 scores cluster around 10–11 (the mean is 10.5), and why a score of 18 is rare (1 in 216). The seed is fixed (2024), so these numbers are the same on every run. The `ways` table in the program was checked by enumerating all 216 outcomes.

## 11.6 OSE Checkpoint C

File: [`projects/ose-character-manager/checkpoint-c/character.asm`](../../projects/ose-character-manager/checkpoint-c/character.asm)

Checkpoint B plus dice:

```text
1) Show character sheet
2) Edit an ability score
3) Edit the name
4) Roll new ability scores (3d6, in order)
5) Set the random seed (repeatable rolls)
q) Quit
```

At startup it calls `rng_seed_system`, so every run rolls differently; if the kernel cannot supply randomness it falls back to a fixed seed and says so. Option 4 rolls 3d6 for each of the six abilities in order and shows the sheet. Option 5 asks for a seed (0 to 4,294,967,295, validated like any number) so a roll can be repeated.

> **Rules note.** "Roll 3d6 in order" is the method this book uses as its simplified rule; the modifier table is also this book's own (3–8: −1, 9–12: 0, 13–18: +1). Consult the actual game rules before playing with them.

<!-- expect: printf '5\n12345\n4\n1\nq\n' | ../../projects/ose-character-manager/checkpoint-c/character => STR 11 --><!-- expect: printf '5\n12345\n4\n1\nq\n' | ../../projects/ose-character-manager/checkpoint-c/character => INT 10 --><!-- expect: printf '5\n12345\n4\n1\nq\n' | ../../projects/ose-character-manager/checkpoint-c/character => WIS 13 --><!-- expect: printf '5\n12345\n4\n1\nq\n' | ../../projects/ose-character-manager/checkpoint-c/character => DEX 15 --><!-- expect: printf '5\n12345\n4\n1\nq\n' | ../../projects/ose-character-manager/checkpoint-c/character => CON 11 --><!-- expect: printf '5\n12345\n4\n1\nq\n' | ../../projects/ose-character-manager/checkpoint-c/character => CHA 11 -->With seed 12345 the six rolls are STR 11, INT 10, WIS 13, DEX 15, CON 11, CHA 11, and the Python model produces exactly those six numbers.

### Testing a random program

The trick for testing randomness is that **a seeded generator is not random at all**. `make test` runs the Checkpoint B scenarios again (the only change in their expected output is the two new menu lines) plus new ones:

| Test | What it checks |
|---|---|
| `roll-seeded` | seed 12345, one roll: the sheet matches the model |
| `roll-repeatable` | seed 99, roll, seed 99, roll: two identical sheets (checked) |
| `seed-validation` | `abc`, `-1`, `4294967296`, empty line are rejected; `0` and `4294967295` accepted |
| `roll-then-edit` | roll, then edit a score by hand |

There is also a sanity script, `tests/check_ranges.sh`: it rolls with 300 different seeds (1,800 scores) and checks that every score is in 3–18, that every printed modifier follows the rule, and that the average is near 10.5. Result: `1800 scores, mean 10.493 (expected 10.5)`.

*A refinement made during testing:* a seed such as `4294967296` is a whole number, just too large, so the program now shows "Please enter a number from 0 to 4294967295." instead of the misleading "Please type a whole number." (Checkpoint B got the same fix.)

## 11.7 Guided exercises

1. Change `histogram.asm` to roll **2d6** 3,600 times. The `ways` table becomes 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1 for sums 2 to 12. Predict the shape first.
2. Change `bias.asm` to `mod 10`. Predict the counts for the 256 byte values before running (hint: 256 = 10 × 25 + 6), then for the accepted range below 250.
3. Roll a d20 2,000 times with seed 99 and count the natural 20s. About how many do you expect? Why is the exact number not 100?
4. Write `roll_4d6_drop()`: roll four d6, add them, subtract the lowest. (A popular house-rule method, not a claim about any official ruleset.) Roll six scores with seed 5 and compare their average with 3d6's 10.5.

## 11.8 Independent challenge

`rng_next32` returns 0 forever if the state is 0. Make the generator safe: seed it on first use if it has never been seeded, so that forgetting to seed produces a random roll instead of a hang (see §11.9). Decide: is silently "fixing" a forgotten seed good design, or does it hide a bug? Write two sentences defending your answer.

## 11.9 Broken program

[`debugging/broken/11-no-seed/`](../../debugging/broken/11-no-seed/) rolls 3d6 once and prints it. It never finishes: `timeout 2 ./broken` is killed (exit status 124). Diagnose it with the debugger. Look at `rng_state` (`x/gx &rng_state`), and at what `rng_next32` returns and what the rejection threshold `r12d` is. Explain why two reasonable design decisions combine into a hang.

## 11.10 Documentation exercise

1. In the Intel SDM, find the `CPUID` bit that says `rdrand` is supported (Vol. 2, *CPUID*, leaf `01H`, `ECX` bit 30). On your own machine, `grep -m1 -w rdrand /proc/cpuinfo` should list `rdrand` if your CPU has it. What would your program do if it did not?
2. In `man 2 getrandom`, find what `GRND_NONBLOCK` and `GRND_RANDOM` do, and the error returned when `GRND_NONBLOCK` is set and the pool is not ready. Why does `random(7)` advise against `GRND_RANDOM` for almost every purpose?
3. Read Lemire's paper ([Fast Random Integer Generation in an Interval](https://arxiv.org/abs/1805.10941)) and explain, in your own words, how his method avoids a division on most draws, compared with the `neg`/`div` threshold used here.

## 11.11 Summary

- Randomness comes from the OS/hardware (unpredictable, slow, unrepeatable) or from a PRNG (fast, repeatable, predictable). Use the first to seed the second.
- `getrandom` is system call 318. `rdrand` can fail: check the carry flag, retry a limited number of times, and check `CPUID` first.
- `value mod n` is biased unless `n` divides the range. Rejection sampling (discard draws below `2³² mod n`) makes every result equally likely.
- A die needs `1 … n`, not `0 … n−1`.
- A seed makes a random program repeatable, so it can be tested; test the generator against an independent model and the program against known seeds.
- A PRNG with a zero state is stuck, and a rejection loop around it never ends.

## 11.12 Transfer

*Checked:* the code and results below come from `ch11` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

Every language has the pattern you built: a seeded generator, then a conversion to a range. With seed 12345 and three rolls of a d6, each ran twice and repeated itself exactly:

| Language | Rolls | How |
|---|---|---|
| **Python** | `[4, 6, 1]` | `random.seed(12345)`, `random.randint(1, 6)` |
| **C** | `4 6 6` | `srand(12345)`, `rand() % 6 + 1` (the *biased* method of §11.4) |
| **Zig** | `3 4 3` | `std.Random.DefaultPrng.init(12345)`, `intRangeAtMost(u8, 1, 6)` |
| **Rust** (`rand` crate 0.10.3) | `[4, 2, 6]` | `StdRng::seed_from_u64(12345)`, `random_range(1..=6)` |

The sequences differ between languages because each uses a different generator; what matches is that a *seed* makes a run repeatable, option 5 of the menu. (In `rand` 0.10.3 the method comes from the trait `RngExt`; the crate's API has changed between versions.)

glibc also provides `arc4random_uniform(upper_bound)`: this system's `man arc4random` says it "returns a uniformly-distributed value less than" the bound, the same promise `rng_uniform` makes with rejection sampling (§11.4). Called in two separate runs, it printed 3 and then 0: unlike the seeded generators above, it is not repeatable.

**OSE milestone:** **Checkpoint C** — dice rolls (3d6), editable fields, and structured functions.
