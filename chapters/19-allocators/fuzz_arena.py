# fuzz_arena.py - N random commands for arena.asm. Sizes are mostly small so the arena fills up and empties again.
import random, sys
random.seed(int(sys.argv[2]) if len(sys.argv) > 2 else 11)
for _ in range(int(sys.argv[1])):
    r = random.random()
    if r < 0.40:   print(f"a {random.choice([1, 1, 2, 3, 7, 12, 40, 100, 600, 3000, 5000])} {random.choice([1, 2, 4, 8, 16, 64, 4096])}")
    elif r < 0.52: print("m")
    elif r < 0.64: print("r")
    elif r < 0.70: print("x")
    elif r < 0.78: print(f"t {random.randint(0, 3000)}")
    elif r < 0.90: print("s")
    else:          print(random.choice(["a 5 3", "a 5 0", "a 5 8192", "a 5", "a", "m 1", "q", "", "a  5 4", "a 5 4 ", "A 1 1", "s s", "t -1", "t 99999999999"]))
