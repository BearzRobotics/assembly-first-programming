# challenge-sizeclass-fuzz.py - N random commands for challenge-sizeclass.asm (usage: SEED N). It remembers live and dead handles so that it
# can send valid ones, stale ones, and sometimes nonsense.
import random, sys

rng = random.Random(int(sys.argv[1]))
BIT = 0x80000000
pools = [[4, [0] * 4, [0, 1, 2, 3]], [4, [0] * 4, [0, 1, 2, 3]]]       # capacity, generations, free list
live, dead = [], []
for _ in range(int(sys.argv[2])):
    r = rng.random()
    if r < 0.40:
        size = rng.choice([1, 4, 8, 16, 16, 17, 30, 64, 64, 65, 0, 100])
        print(f"a {size} {rng.randint(0, 99999)}")
        if 1 <= size <= 64:
            c = 0 if size <= 16 else 1
            cap, gens, free = pools[c]
            if not free:
                free = pools[c][2] = list(range(cap, cap * 2)); gens += [0] * cap; pools[c][0] = cap * 2
            i = free.pop(0); gens[i] += 1
            live.append((c, i, gens[i]))
    elif r < 0.62 and live:
        h = live.pop(rng.randrange(len(live)))
        print(f"f {h[1] | (BIT if h[0] else 0)} {h[2]}")
        pools[h[0]][1][h[1]] += 1; pools[h[0]][2].insert(0, h[1]); dead.append(h)
    elif r < 0.72 and dead:
        h = rng.choice(dead); print(f"{rng.choice('gf')} {h[1] | (BIT if h[0] else 0)} {h[2]}")
    elif r < 0.85 and live:
        h = rng.choice(live); print(f"g {h[1] | (BIT if h[0] else 0)} {h[2]}")
    elif r < 0.92:
        print("s")
    else:
        print(rng.choice([f"g {rng.randint(0, 40)} {rng.randint(0, 9)}", f"f {BIT + rng.randint(0, 40)} {rng.randint(0, 9)}", "g 4294967295 1", "a 8", "a", "x", "s 1", "g 1  2"]))
