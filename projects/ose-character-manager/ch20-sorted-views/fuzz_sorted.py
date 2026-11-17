# fuzz_sorted.py - random sessions for Chapter 20's commands, checked against a model written the plain way.
# Usage:  python3 fuzz_sorted.py SEED COMMANDS  > input.txt   (writes the command lines)
#         python3 fuzz_sorted.py SEED COMMANDS --expect       (writes the lines the program must print)
# The model keeps the party as a Python list of characters (name, level, hit points, maximum, MARKED), sorts with Python's
# stable `sorted`, and keeps the undo stack as a list of (character, index). Compared are the party list (8), the totals (t),
# every row printed by o (order) and M (list the marked), and the messages of m. Add, remove, undo, h and d are in the mix
# so that the marks have to follow their characters through every change; the party grows past 64 characters so that the
# bitset's words have to carry bits across.
import random, sys
seed, n = int(sys.argv[1]), int(sys.argv[2])
expect = "--expect" in sys.argv
rnd = random.Random(seed)
party = [["Brannoc Thistledown", 1, 8, 8, 0], ["Isolde Verrane", 2, 9, 9, 0], ["Pip Underbough", 1, 4, 4, 0], ["Zenobar the Grey", 3, 6, 6, 0]]
undo, current = [], 0
pool = ["Alder", "alder", "Briar", "Cedar", "Dogwood", "Elm", "Fennel", "Gorse", "Hazel", "ivy", "Ivy", "Juniper", "Kestrel", "Linden", "Pip"]
cmds, out = [], []
def swapcase_some(s):
    return "".join(c.swapcase() if rnd.random() < 0.3 else c for c in s)
def find(name):
    for i, c in enumerate(party):
        if c[0].lower() == name.lower():
            return i
    return -1
def row(i, extra="", tag=False):
    c = party[i]
    return f"{i + 1}. {c[0]} (level {c[1]}){extra}" + ("  [marked]" if tag and c[4] else "") + ("  <- current" if i == current else "")
for _ in range(n):
    r = rnd.random()
    if r < 0.10:
        k = rnd.choice("dhtt")
        cmds += [k]
        if k == "d":
            for c in party: c[2] = max(c[2] - 1, 0)
        elif k == "h":
            for c in party:
                if c[2] < c[3]: c[2] += 1
        else:
            out += [f"Party totals - characters: {len(party)}, XP: 0, HP: {sum(c[2] for c in party)}/{sum(c[3] for c in party)}"]
    elif r < 0.30:                                  # add (the party grows)
        name = rnd.choice(pool) + rnd.choice(["", " " + rnd.choice(pool)])
        cmds += ["7", name]; party.append([name, 1, 4, 4, 0])
    elif r < 0.42:                                  # remove, usually someone who is there
        if party and rnd.random() < 0.85:
            name = swapcase_some(rnd.choice(party)[0])
        else:
            name = "Nobody Here"
        cmds += ["r", name]
        i = find(name)
        if i >= 0:
            undo.append((party[i], i)); del party[i]
            if current > i: current -= 1
            current = max(0, min(current, len(party) - 1)) if party else 0
    elif r < 0.52:                                  # undo: the character returns with its mark
        cmds += ["u"]
        if undo:
            ch, i = undo.pop()
            i = min(i, len(party)); party.insert(i, ch); current = i
    elif r < 0.58:                                  # choose
        if party:
            k = rnd.randint(1, len(party)); cmds += ["9", str(k)]; current = k - 1
    elif r < 0.72:                                  # mark or unmark
        if party:
            k = rnd.randint(1, len(party)); cmds += ["m", str(k)]
            c = party[k - 1]
            out += [("Unmarked " if c[4] else "Marked ") + c[0] + "."]
            c[4] = 1 - c[4]
        else:
            cmds += ["m"]; out += ["The party is empty."]
    elif r < 0.82:                                  # list the marked
        cmds += ["M"]
        m = [i for i, c in enumerate(party) if c[4]]
        out += [f"Marked characters ({len(m)}):"] + [row(i) for i in m] if m else ["No characters are marked."]
    elif r < 0.94:                                  # order by a column
        if not party:
            cmds += ["o"]; out += ["The party is empty."]
        else:
            k = rnd.randint(1, 4); cmds += ["o", str(k)]
            key = [lambda c: c[0].lower(), lambda c: c[1], lambda c: 0, lambda c: c[2]][k - 1]
            order = sorted(range(len(party)), key=lambda i: key(party[i]))   # stable, like the program's sorts
            title = ["name", "level", "xp", "hit points"][k - 1]
            out += [f"The party by {title} (the party itself is unchanged):"]
            for i in order:
                extra = "  xp 0" if k == 3 else f"  hp {party[i][2]}/{party[i][3]}" if k == 4 else ""
                out += [row(i, extra, True)]
    else:                                           # list the party
        cmds += ["8"]
        out += [row(i) for i in range(len(party))]
if expect:
    print("\n".join(out))
else:
    print("\n".join(cmds + ["q"]))
