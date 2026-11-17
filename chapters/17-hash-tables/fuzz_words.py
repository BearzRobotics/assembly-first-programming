# fuzz_words.py - N random commands for words.asm. The words come from a pool of about 150, so the table fills, grows, shrinks
# (by deletions), and has plenty of collisions and wrap-arounds. Usage: python3 -I fuzz_words.py SEED N
import random, string, sys
rng = random.Random(int(sys.argv[1]))
n = int(sys.argv[2])
pool = ["w%d" % i for i in range(90)] + ["".join(rng.choice(string.ascii_lowercase) for _ in range(rng.randint(1, 12))) for _ in range(60)]
pool += ["x" * 32, "y" * 31]
for _ in range(n):
    r = rng.random()
    w = rng.choice(pool)
    if r < 0.45:   print(f"p {w} {rng.choice([0, 1, 7, 99, 65535, 4294967295, rng.randint(0, 10**6)])}")
    elif r < 0.70: print(f"d {w}")
    elif r < 0.88: print(f"g {w}")
    elif r < 0.93: print(rng.choice("nkth"))
    else: print(rng.choice(["", "p", "p w1", "p w1 x", "p w1 -1", "p w1 4294967296", "g", "d ", "g a b", "z", "n x", "p " + "q" * 33 + " 1",
                            "t t", " g w1", "p w1 1 2", "G w1", "g " + "q" * 33]))
