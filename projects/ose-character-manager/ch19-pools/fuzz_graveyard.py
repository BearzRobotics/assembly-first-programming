# fuzz_graveyard.py - random add / remove / undo / list / graveyard / statistics commands for the Chapter 19 character manager,
# checked against a model made of Python lists.
# Usage:  python3 fuzz_graveyard.py SEED COMMANDS  > input.txt   (writes the command lines)
#         python3 fuzz_graveyard.py SEED COMMANDS --expect       (writes what the program must print on the lines that matter)
# The lines that matter: the party list (8) and the graveyard list (g), which both look like "N. Name (level L)...", the empty-graveyard
# message, and the two lines of k: how many graveyard slots are in use out of how many (the pool starts with 4 and doubles when it is
# full) and how many scratch-arena bytes the PREVIOUS command used. That last number is computed here by simulating the 4096-byte text
# buffer of lib's sb_* functions: pieces are appended, and when a piece does not fit the buffer is written out and starts again.
import random, sys

seed, n = int(sys.argv[1]), int(sys.argv[2])
expect = "--expect" in sys.argv
rnd = random.Random(seed)
CHUNK, ARENA_CAP = 4096, 65536
party = [["Brannoc Thistledown", 1], ["Isolde Verrane", 2], ["Pip Underbough", 1], ["Zenobar the Grey", 3]]
undo, current = [], 0                      # undo: [name, level, index], most recent last
live, cap = 0, 4                           # the pool
words = ["Alder", "Briar", "Cedar", "Dogwood", "Elm", "Fennel", "Gorse", "Hazel", "Ivy", "Juniper", "Kestrel", "Linden",
         "Marigold", "Nettle", "Oakheart", "Pennyroyal"]
scratch_last = 0
cmds, out = [], []


def used(pieces):
    fill = 0
    for p in pieces:
        if CHUNK - fill < len(p):
            fill = 0
        fill += len(p)
    return fill


def find(name):
    for i, (nm, _) in enumerate(party):
        if nm.lower() == name.lower():
            return i
    return -1


for _ in range(n):
    r = rnd.random()
    last_used = 0
    if r < 0.33:                                                   # add a character
        name = rnd.choice(words) + " " + rnd.choice(words)
        cmds += ["7", name]
        party.append([name, 1])
    elif r < 0.55:                                                 # remove by name (sometimes a name nobody has)
        if party and rnd.random() < 0.9:
            name = "".join(c.swapcase() if rnd.random() < 0.3 else c for c in rnd.choice(party)[0])
        else:
            name = "Nobody Here"
        cmds += ["r", name]
        i = find(name)
        if i >= 0:
            nm, lv = party.pop(i)
            undo.append([nm, lv, i])
            if live == cap:
                cap *= 2
            live += 1
            if current > i:
                current -= 1
            if not party:
                current = 0
            elif current >= len(party):
                current = len(party) - 1
    elif r < 0.73:                                                 # undo
        cmds += ["u"]
        if undo:
            nm, lv, idx = undo.pop()
            live -= 1
            idx = min(idx, len(party))
            party.insert(idx, [nm, lv])
            current = idx
    elif r < 0.84:                                                 # list the party
        cmds += ["8"]
        pieces = []
        for i, (nm, lv) in enumerate(party):
            out.append(f"{i + 1}. {nm} (level {lv})" + ("  <- current" if i == current else ""))
            pieces += [str(i + 1), ". ", nm, " (level ", str(lv), ")"] + (["  <- current"] if i == current else []) + ["\n"]
        last_used = used(pieces)
    elif r < 0.94:                                                 # the graveyard, newest first
        cmds += ["g"]
        if not undo:
            out.append("The graveyard is empty.")
        else:
            pieces = []
            for k, (nm, lv, idx) in enumerate(reversed(undo)):
                out.append(f"{k + 1}. {nm} (level {lv}), was number {idx + 1}")
                pieces += [str(k + 1), ". ", nm, " (level ", str(lv), ")", ", was number ", str(idx + 1), "\n"]
            last_used = used(pieces)
    else:                                                          # statistics: the arena figure is the previous command's
        cmds += ["k"]
        out.append(f"Graveyard pool: {live} of {cap} slots in use.")
        out.append(f"Scratch arena: the last command used {scratch_last} of {ARENA_CAP} bytes.")
        continue                                                   # k does not count itself: scratch_last stays
    scratch_last = last_used

if expect:
    print("\n".join(out))
else:
    print("\n".join(cmds + ["q"]))
