# fuzz_saveload.py SEED ROUNDS - random parties through the whole save/load path, against a Python model.
# For each round: write a random valid party in the CANONICAL file format; have ./character load it and list it
# (the listing must match what Python expects); then have it SAVE the party again (the new file must be
# byte-for-byte identical to the one Python wrote). Names deliberately include = # [ ] and edge spaces.
import os, random, subprocess, sys, tempfile
seed, rounds = int(sys.argv[1]), int(sys.argv[2])
rnd = random.Random(seed)
CLASSES = ["Fighter", "Cleric", "Magic-User", "Thief"]
PRINTABLE = [chr(c) for c in range(32, 127)]

def make_name():
    n = rnd.choice([1, 2, 5, 12, 31, 32, rnd.randint(1, 32)])
    return "".join(rnd.choice(PRINTABLE) for _ in range(n))

def make_char():
    hp_max = rnd.choice([1, 4, 9, 65535, rnd.randint(1, 65535)])
    return dict(name=make_name(), cls=rnd.choice(CLASSES), level=rnd.choice([1, 14, rnd.randint(1, 14)]),
                xp=rnd.choice([0, 4294967295, rnd.randint(0, 4294967295), rnd.randint(0, 5000)]),
                hp=rnd.choice([0, hp_max, rnd.randint(0, hp_max)]), hp_max=hp_max,
                scores=[rnd.choice([3, 18, rnd.randint(3, 18)]) for _ in range(6)])

def canonical(party, current):
    out = "# OSE character manager save file\nformat=1\ncurrent=%d\n" % current
    for c in party:
        out += "\n[character]\nname=%s\nclass=%s\nlevel=%d\nxp=%d\nhp=%d\nhp_max=%d\n" % (
            c["name"], c["cls"], c["level"], c["xp"], c["hp"], c["hp_max"])
        for k, v in zip(("str", "int", "wis", "dex", "con", "cha"), c["scores"]):
            out += "%s=%d\n" % (k, v)
    return out

def expected_listing(party, current):
    if not party:
        return []                   # listing an empty party prints nothing
    return ["%d. %s (level %d)%s" % (i + 1, c["name"], c["level"], "  <- current" if i == current else "")
            for i, c in enumerate(party)]

bad = 0
with tempfile.TemporaryDirectory() as d:
    src, dst = os.path.join(d, "in.ini"), os.path.join(d, "out.ini")
    for r in range(rounds):
        party = [make_char() for _ in range(rnd.choice([0, 1, 2, 3, 5, 9, 15, rnd.randint(0, 20)]))]
        current = rnd.randrange(len(party)) if party else 0
        text = canonical(party, current)
        open(src, "w", newline="").write(text)
        if os.path.exists(dst): os.remove(dst)
        p = subprocess.run(["./character"], input=f"l\n{src}\n8\ns\n{dst}\nq\n", capture_output=True, text=True, timeout=30)
        # the output is: menu, "Loaded ...", menu, THE LISTING, menu, "Saved ...", menu, "Goodbye."
        segs = p.stdout.split("q) Quit\n> ")
        got = [l for l in segs[2].split("\n1) Show")[0].splitlines() if l.strip()]
        want = expected_listing(party, current)
        saved = open(dst, newline="").read() if os.path.exists(dst) else None
        if got != want or saved != text:
            bad += 1
            print(f"FAIL  seed {seed} round {r}: {len(party)} characters, current {current}")
            if got != want: print("   listing differs:", got[:3], "...", want[:3])
            if saved != text: print("   saved file differs from the canonical text")
            if bad >= 3: break
print(f"{'pass' if not bad else 'FAIL'}  seed {seed}: {rounds} random parties loaded, listed, and saved back identically" if not bad else "")
sys.exit(1 if bad else 0)
