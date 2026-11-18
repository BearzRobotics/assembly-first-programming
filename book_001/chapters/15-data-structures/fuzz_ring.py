# fuzz_ring.py - N random commands for ring.asm. Enqueues are a bit more likely than dequeues so the queue fills up.
import random, sys
random.seed(7)
for _ in range(int(sys.argv[1])):
    r = random.random()
    if r < 0.45:   print(f"e {random.randint(0, 99999)}")
    elif r < 0.85: print("d")
    elif r < 0.95: print("p")
    else:          print(random.choice(["x", "e", "e x", "e -1", "e 4294967296", ""]))
