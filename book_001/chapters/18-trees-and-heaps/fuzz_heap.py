# fuzz_heap.py - N random commands for heap.asm. Priorities come from a small range so there are many ties
# (payloads break them), pushes outnumber pops so the heap grows, and now and then a build or a junk line appears.
import random, sys
rnd = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 18)
for _ in range(int(sys.argv[1])):
    r = rnd.random()
    if r < 0.38:
        print(f"e {rnd.choice([rnd.randint(0, 9), rnd.randint(0, 99999), rnd.randint(0, 4294967295)])} {rnd.randint(0, 20)}")
    elif r < 0.66:
        print("x")
    elif r < 0.73:
        print("k")
    elif r < 0.80:
        print("s")
    elif r < 0.84:
        print("o")
    elif r < 0.88:
        print("c")
    elif r < 0.93:
        print(rnd.choice("bB") + "".join(" " + str(rnd.randint(0, 30)) for _ in range(rnd.randint(0, 20))))
    elif r < 0.95:
        print(rnd.choice("bB") + "".join(" " + str(rnd.randint(0, 99)) for _ in range(70)))
    else:
        print(rnd.choice(["", "z", "x x", "e", "e 1", "e 1 2 3", "e a b", "e -1 4", "e 4294967296 1", "b 1 x", "l", "s s"]))
