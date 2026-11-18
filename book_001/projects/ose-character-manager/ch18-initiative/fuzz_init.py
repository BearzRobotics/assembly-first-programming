# fuzz_init.py - random sessions for the initiative (i) and alphabetical (n) commands, checked against a model.
# Usage:  python3 fuzz_init.py SEED COMMANDS  > input.txt      (the command lines; the first one sets the random seed)
#         python3 fuzz_init.py SEED COMMANDS --expect          (the lines i and n must print)
# The model holds the party as a list of [name, dex], the undo stack, and the SAME random generator as lib/random_functions.inc
# (a splitmix64 seeding, an xorshift64* step, rejection sampling), so it predicts every roll, not just their range.
import random, sys

M = (1 << 64) - 1
state = 1


def rng_seed(n):
    global state
    x = (0x9E3779B97F4A7C15 + n) & M
    x ^= x >> 30
    x = (x * 0xBF58476D1CE4E5B9) & M
    x ^= x >> 27
    x = (x * 0x94D049BB133111EB) & M
    x ^= x >> 31
    state = x or 1


def next32():
    global state
    x = state
    x ^= x >> 12
    x ^= (x << 25) & M
    x ^= x >> 27
    state = x
    return ((x * 0x2545F4914F6CDD1D) & M) >> 32


def uniform(n):
    thr = ((1 << 32) - n) % n
    while True:
        r = next32()
        if r >= thr:
            return r % n


def modifier(dex):
    return -1 if dex < 9 else (0 if dex < 13 else 1)


def height_of_tree(names):
    """Insert indices 0..n-1 into a binary search tree ordered by lowercase name (equal goes right); return its height."""
    root, depth = None, 0
    nodes = []                                       # [name, left, right]
    for name in names:
        nodes.append([name.lower(), None, None])
        i = len(nodes) - 1
        if root is None:
            root = i
            depth = 1
            continue
        cur, d = root, 1
        while True:
            d += 1
            side = 1 if nodes[i][0] < nodes[cur][0] else 2
            if nodes[cur][side] is None:
                nodes[cur][side] = i
                break
            cur = nodes[cur][side]
        depth = max(depth, d)
    return depth


seed, n = int(sys.argv[1]), int(sys.argv[2])
expect = "--expect" in sys.argv
rnd = random.Random(seed)
party = [["Brannoc Thistledown", 9], ["Isolde Verrane", 11], ["Pip Underbough", 17], ["Zenobar the Grey", 10]]
undo = []
pool = ["alder", "Briar", "cedar", "Dogwood", "Elm", "fennel", "Gorse", "hazel", "IVY", "Juniper", "AL", "al", "Zed", "zed", "Brannoc Thistledown"]
first = rnd.randint(0, 4294967295)
cmds, out = [f"5\n{first}"], []
rng_seed(first)
for _ in range(n):
    r = rnd.random()
    if r < 0.22:
        name = rnd.choice(pool) + rnd.choice(["", " " + rnd.choice(pool)])
        cmds += ["7", name]
        party.append([name, rnd.choice([10])])
    elif r < 0.40:
        name = rnd.choice(party)[0] if party and rnd.random() < 0.85 else "Nobody Here"
        cmds += ["r", name.swapcase() if rnd.random() < 0.3 else name]
        for i, (nm, _) in enumerate(party):
            if nm.lower() == (cmds[-1]).lower():
                undo.append((party[i], i))
                del party[i]
                break
    elif r < 0.48:
        cmds += ["u"]
        if undo:
            ch, i = undo.pop()
            party.insert(min(i, len(party)), ch)
    elif r < 0.52:
        s = rnd.randint(0, 4294967295)
        cmds += ["5", str(s)]
        rng_seed(s)
    elif r < 0.78:
        cmds += ["i"]
        if not party:
            out.append("The party is empty.")
            continue
        out.append("Initiative order (1d6 plus the DEX modifier, highest first):")
        rolled = []
        for idx, (nm, dex) in enumerate(party):
            roll = uniform(6) + 1
            m = modifier(dex)
            rolled.append((255 - (roll + m), idx, nm, roll, m))
        for pos, (_, idx, nm, roll, m) in enumerate(sorted(rolled), 1):
            out.append(f"{pos}. {nm} (1d6 = {roll}, DEX modifier {'-1' if m < 0 else '+' + str(m)}) = {roll + m}")
    else:
        cmds += ["n"]
        if not party:
            out.append("The party is empty.")
            continue
        out.append("Names in alphabetical order:")
        order = sorted(range(len(party)), key=lambda i: party[i][0].lower())     # sorted() is stable: equal names keep party order
        for pos, i in enumerate(order, 1):
            out.append(f"{pos}. {party[i][0]} (party position {i + 1})")
        out.append(f"(binary search tree: {len(party)} nodes, height {height_of_tree([p[0] for p in party])})")
print("\n".join(out if expect else cmds))
