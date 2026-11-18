#!/usr/bin/env python3
"""model_words.py - an independent model of words.asm: the same commands, the same output, down to the slot numbers.

It re-implements the algorithm from the chapter text (FNV-1a, a power-of-two table with linear probing, grow when more than
three quarters full, backward-shift deletion, swap-remove on the key and value columns), not the assembly.
Usage: python3 -I model_words.py < commands
"""
import sys

MASK32 = 0xFFFFFFFF


def fnv1a(data):
    h = 0x811C9DC5
    for b in data:
        h = ((h ^ b) * 0x01000193) & MASK32
    return h


class Index:
    """slots[i] is None (empty) or (hash, row)."""

    def __init__(self):
        self.slots = []        # empty list = no storage yet
        self.count = 0

    def reserve(self, extra):
        needed = self.count + extra
        cap = len(self.slots)
        while needed * 4 > cap * 3:
            cap = max(16, cap * 2)
        if cap != len(self.slots):
            new = [None] * cap
            for s in self.slots:                      # old slot order, using the stored hashes
                if s is not None:
                    i = s[0] & (cap - 1)
                    while new[i] is not None:
                        i = (i + 1) & (cap - 1)
                    new[i] = s
            self.slots = new

    def insert(self, h, row):
        self.reserve(1)
        mask = len(self.slots) - 1
        i = h & mask
        while self.slots[i] is not None:
            i = (i + 1) & mask
        self.slots[i] = (h, row)
        self.count += 1

    def find(self, h, eq):
        if not self.slots:
            return -1
        mask = len(self.slots) - 1
        i = h & mask
        while self.slots[i] is not None:
            if self.slots[i][0] == h and eq(self.slots[i][1]):
                return self.slots[i][1]
            i = (i + 1) & mask
        return -1

    def remove(self, h, row):
        if not self.slots:
            return False
        mask = len(self.slots) - 1
        i = h & mask
        while self.slots[i] is not None and self.slots[i] != (h, row):
            i = (i + 1) & mask
        if self.slots[i] is None:
            return False
        j = i
        while True:
            j = (j + 1) & mask
            if self.slots[j] is None:
                break
            home = self.slots[j][0] & mask
            if ((j - home) & mask) >= ((j - i) & mask):
                self.slots[i] = self.slots[j]
                i = j
        self.slots[i] = None
        self.count -= 1
        return True

    def retarget(self, h, old, new):
        mask = len(self.slots) - 1
        i = h & mask
        while self.slots[i] is not None and self.slots[i] != (h, old):
            i = (i + 1) & mask
        if self.slots[i] is None:
            return False
        self.slots[i] = (h, new)
        return True

    def displacements(self):
        hist = [0] * 16
        mask = len(self.slots) - 1
        for i, s in enumerate(self.slots):
            if s is not None:
                hist[min(((i - (s[0] & mask)) & mask), 15)] += 1
        return hist


def run(text):
    keys, vals, idx = [], [], Index()
    out = []
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    for line in lines:
        b = line.encode("latin-1")
        if len(b) > 100 or not b:
            out.append("unknown command")
            continue
        c = chr(b[0])
        if c in "nkth":
            if len(b) != 1:
                out.append("unknown command")
                continue
            if c == "n":
                out.append(f"{len(keys)} words, {len(idx.slots)} slots")
            elif c == "k":
                out.append("keys:" + ("".join(" " + k.decode("latin-1") for k in keys) if keys else " (none)"))
            elif c == "t":
                if idx.count == 0:
                    out.append("table is empty")
                else:
                    for i, s in enumerate(idx.slots):
                        if s is not None:
                            out.append(f"slot {i}: hash {s[0]:08x} row {s[1]} {keys[s[1]].decode('latin-1')}")
            else:
                hist = idx.displacements() if idx.slots else [0] * 16
                for d, n in enumerate(hist):
                    if n:
                        out.append(f"disp {d}: {n} " + "#" * min(n, 60))
            continue
        if c not in "pgd" or len(b) < 3 or b[1:2] != b" ":
            out.append("unknown command")
            continue
        rest = b[2:]
        sp = rest.find(b" ")
        w = rest if sp < 0 else rest[:sp]
        if not w or len(w) > 32:
            out.append("unknown command")
            continue
        text_w = w.decode("latin-1")
        eq = lambda row, w=w: keys[row] == w
        if c in "gd":
            if sp >= 0:
                out.append("unknown command")
                continue
            row = idx.find(fnv1a(w), eq)
            if c == "g":
                out.append(f"{text_w} = {vals[row]}" if row >= 0 else f"{text_w}: missing")
            elif row < 0:
                out.append(f"{text_w}: missing")
            else:
                value = vals[row]
                idx.remove(fnv1a(w), row)
                last = len(keys) - 1
                if row != last:
                    moved = keys[last]
                    keys[row], vals[row] = keys[last], vals[last]
                    idx.retarget(fnv1a(moved), last, row)
                keys.pop()
                vals.pop()
                out.append(f"deleted {text_w} ({value})")
            continue
        # put
        if sp < 0 or len(rest) <= sp + 1:
            out.append("unknown command")
            continue
        digits = rest[sp + 1:]
        if not all(48 <= d <= 57 for d in digits) or int(digits) > MASK32:
            out.append("unknown command")
            continue
        n = int(digits)
        row = idx.find(fnv1a(w), eq)
        if row >= 0:
            out.append(f"put {text_w} = {n} (was {vals[row]})")
            vals[row] = n
        else:
            keys.append(w)
            vals.append(n)
            idx.insert(fnv1a(w), len(keys) - 1)
            out.append(f"put {text_w} = {n} (new)")
    return "\n".join(out) + ("\n" if out else "")


if __name__ == "__main__":
    sys.stdout.write(run(sys.stdin.buffer.read().decode("latin-1")))
