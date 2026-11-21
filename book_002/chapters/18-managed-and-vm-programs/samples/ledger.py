"""ledger.py: totals a list of "name amount" lines; amounts over a limit are flagged."""
LIMIT = 500


def parse(line):
    name, amount = line.split()
    return name, int(amount)


def total(lines):
    t = 0
    flagged = []
    for line in lines:
        name, amount = parse(line)
        t += amount
        if amount > LIMIT:
            flagged.append(name)
    return t, flagged


if __name__ == "__main__":
    import sys
    t, f = total(sys.stdin.read().splitlines())
    print(t, ",".join(f) or "-")
