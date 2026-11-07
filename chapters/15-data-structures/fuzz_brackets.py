# fuzz_brackets.py - write N random lines of brackets and a few letters, for comparing brackets.asm with the model.
import random, sys
random.seed(2026)
alphabet = "()[]{}()[]{}ab "
for _ in range(int(sys.argv[1])):
    print("".join(random.choice(alphabet) for _ in range(random.randint(0, 24))))
