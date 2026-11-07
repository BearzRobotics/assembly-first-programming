# fuzz_lists.py - N random commands for lists.asm. Values are small so that "remove" often finds something,
# and enough nodes are added to need more than one pool block (255 nodes per block).
import random, sys
random.seed(11)
n = int(sys.argv[1])
for i in range(n):
    r = random.random()
    grow = 0.55 if i < n // 2 else 0.30       # first half mostly adds, second half mostly removes
    if r < grow / 2:        print(f"f {random.randint(0, 60)}")
    elif r < grow:          print(f"b {random.randint(0, 60)}")
    elif r < grow + 0.30:   print(f"r {random.randint(0, 60)}")
    elif r < grow + 0.34:   print("v")
    elif r < grow + 0.40:   print("p")
    else:                   print(random.choice(["x", "f", "f x", "r -1", "b 4294967296", ""]))
