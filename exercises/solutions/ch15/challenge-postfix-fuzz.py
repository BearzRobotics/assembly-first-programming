# challenge-postfix-fuzz.py - N random expressions: mostly valid postfix, some broken in assorted ways.
import random, sys
rnd = random.Random(3)
for _ in range(int(sys.argv[1])):
    toks, depth = [], 0
    for _ in range(rnd.randint(0, 12)):
        if depth >= 2 and rnd.random() < 0.5:
            toks.append(rnd.choice("+-*")); depth -= 1
        else:
            toks.append(str(rnd.choice([0, 1, 2, 7, 10, 255, 65535, 65536, 4294967295, 4294967296, rnd.randint(0, 1000)]))); depth += 1
    r = rnd.random()
    if r < 0.10: toks.append(rnd.choice(["x", "1x", "-5", "+", "-", "*"]))
    sep = rnd.choice([" ", " ", " ", "  "])
    print(sep.join(toks))
