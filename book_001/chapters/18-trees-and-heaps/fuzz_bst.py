# fuzz_bst.py - N random commands for bst.asm. Keys come from a small range, so there are duplicates, hits and misses,
# deletes of leaves, of nodes with one child and with two, and the free list is reused. Junk lines now and then.
import random, sys
rnd = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 18)
span = rnd.choice([12, 40, 200])
for _ in range(int(sys.argv[1])):
    r = rnd.random()
    k = rnd.randint(0, span) if rnd.random() < 0.97 else rnd.choice([4294967295, 2147483648, 2147483647])
    if r < 0.34:
        print(f"i {k}")
    elif r < 0.52:
        print(f"d {k}")
    elif r < 0.62:
        print(f"f {k}")
    elif r < 0.68:
        print("p")
    elif r < 0.72:
        print("m")
    elif r < 0.78:
        print("h")
    elif r < 0.84:
        print("s")
    elif r < 0.89:
        print("v")
    elif r < 0.93:
        print("r")
    elif r < 0.95:
        print("c")
    else:
        print(rnd.choice(["", "z", "i", "i x", "i 4294967296", "f -1", "d  5", "p p", "i 5 6", "l", "h h", "q"]))
