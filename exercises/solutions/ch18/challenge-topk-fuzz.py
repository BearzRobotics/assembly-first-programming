# challenge-topk-fuzz.py SEED N - random sessions for challenge-topk.asm: many numbers, repeats, changes of K, junk lines.
import random, sys
rnd = random.Random(int(sys.argv[1]))
for _ in range(int(sys.argv[2])):
    r = rnd.random()
    if r < 0.70:
        print("a", rnd.choice([rnd.randint(0, 50), rnd.randint(0, 100000), rnd.randint(0, 4294967295)]))
    elif r < 0.82:
        print("t")
    elif r < 0.90:
        print("k", rnd.choice([1, 2, 3, 5, 8, 16, 40, 100]))
    else:
        print(rnd.choice(["", "x", "a", "a x", "k 0", "k 1000001", "a 4294967296", "t t", "k  5", "k -1"]))
