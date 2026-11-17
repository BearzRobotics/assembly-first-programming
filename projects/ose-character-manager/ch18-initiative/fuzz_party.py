# fuzz_party.py - random add / remove / undo / choose commands for the character manager, checked against a model.
# Usage:  python3 fuzz_party.py SEED COMMANDS  > input.txt   (writes the command lines)
#         python3 fuzz_party.py SEED COMMANDS --expect       (writes what the party list lines must be)
# The model keeps the party as a Python list, the undo stack as a Python list of (character, index), and `current`.
# Only the lines printed by option 8 ("N. Name (level L)", with "<- current") and by option t (the party totals) are compared.
# Chapter 16 added h (everyone heals 1), d (everyone takes 1 damage, never below 0), and t (totals), so a character is
# (name, level, hp_cur, hp_max) and the party is often longer than 8, which makes the program's eight-at-a-time loops run.
import random, sys
seed, n = int(sys.argv[1]), int(sys.argv[2])
expect = "--expect" in sys.argv
rnd = random.Random(seed)
party = [["Brannoc Thistledown", 1, 8, 8], ["Isolde Verrane", 2, 9, 9], ["Pip Underbough", 1, 4, 4], ["Zenobar the Grey", 3, 6, 6]]
undo, current = [], 0
pool = ["Alder", "Briar", "Cedar", "Dogwood", "Elm", "Fennel", "Gorse", "Hazel", "Ivy", "Juniper", "Kestrel", "Linden"]
cmds, out = [], []
def swapcase_some(s):
    return "".join(c.swapcase() if rnd.random() < 0.3 else c for c in s)
def find(name):
    for i, (nm, _, _, _) in enumerate(party):
        if nm.lower() == name.lower():      # ASCII-only names: lower() equals the program's A-Z folding
            return i
    return -1
def lines():
    return [f"{i + 1}. {nm} (level {lv})" + ("  <- current" if i == current else "") for i, (nm, lv, _, _) in enumerate(party)]
for _ in range(n):
    r = rnd.random()
    b = rnd.random()
    if b < 0.2:                                     # a bulk command: d, h, or t
        k = rnd.choice("ddhhtt")
        cmds += [k]
        if k == "d":
            for c in party: c[2] = max(c[2] - 1, 0)
        elif k == "h":
            for c in party:
                if c[2] < c[3]: c[2] += 1
        else:
            out += [f"Party totals - characters: {len(party)}, XP: 0, HP: {sum(c[2] for c in party)}/{sum(c[3] for c in party)}"]
        continue
    if r < 0.30:                                    # add
        name = rnd.choice(pool) + rnd.choice(["", " " + rnd.choice(pool)])
        cmds += ["7", name]; party.append([name, 1, 4, 4])
    elif r < 0.55:                                  # remove (usually an existing name)
        if party and rnd.random() < 0.8:
            name = swapcase_some(rnd.choice(party)[0])
        else:
            name = "Nobody Here"
        cmds += ["r", name]
        i = find(name)
        if i >= 0:
            undo.append((party[i], i)); del party[i]
            if current > i: current -= 1
            current = max(0, min(current, len(party) - 1)) if party else 0
    elif r < 0.75:                                  # undo
        cmds += ["u"]
        if undo:
            ch, i = undo.pop()
            i = min(i, len(party)); party.insert(i, ch); current = i
    elif r < 0.88:                                  # choose a valid number (an empty party asks nothing)
        if party:
            k = rnd.randint(1, len(party)); cmds += ["9", str(k)]; current = k - 1
        else:
            cmds += ["9"]
    else:                                           # list
        cmds += ["8"]
        out += lines()
cmds += ["8", "q"]
out += lines()
print("\n".join(out if expect else cmds))
