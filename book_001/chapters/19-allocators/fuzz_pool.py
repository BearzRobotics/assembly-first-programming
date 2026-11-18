# fuzz_pool.py - N random commands for pool.asm. It tracks which handles are live and which are stale, so that it can
# often send a handle that is valid, often one that WAS valid and is now stale, and sometimes nonsense.
import random, sys
random.seed(int(sys.argv[2]) if len(sys.argv) > 2 else 5)
cap, gens, free = 4, [0] * 4, [0, 1, 2, 3]
live, dead = [], []
for _ in range(int(sys.argv[1])):
    r = random.random()
    if r < 0.40:
        print(f"n {random.randint(0, 99999)}")
        if not free:
            free = list(range(cap, cap * 2)); gens += [0] * cap; cap *= 2
        i = free.pop(0); gens[i] += 1; live.append((i, gens[i]))
    elif r < 0.65 and live:
        h = live.pop(random.randrange(len(live)))
        print(f"f {h[0]} {h[1]}")
        gens[h[0]] += 1; free.insert(0, h[0]); dead.append(h)
    elif r < 0.75 and dead:
        h = random.choice(dead); print(f"{random.choice('gf')} {h[0]} {h[1]}")
    elif r < 0.85 and live:
        h = random.choice(live); print(f"g {h[0]} {h[1]}")
    elif r < 0.92:
        print(random.choice(["p", "s", "p", "s"]))
    else:
        print(random.choice([f"g {random.randint(0, 40)} {random.randint(0, 9)}", f"f {random.randint(0, 40)} {random.randint(0, 9)}",
                             "g 4294967295 1", "g 0 0", "f 0 0", "n", "n x", "g 1", "z", "", "g 1  2", "p 1", "n 4294967296"]))
