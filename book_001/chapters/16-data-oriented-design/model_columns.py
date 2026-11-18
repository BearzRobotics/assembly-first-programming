#!/usr/bin/env python3
"""model_columns.py - an independent model of columns.asm: the same commands on a plain Python list of dicts.
Reads commands from standard input, prints what columns.asm should print. (No columns, on purpose: a different design.)"""
import re
import sys

CAPACITY, XP_MAX, HP_LIMIT, LEVEL_LIMIT = 64, 16777215, 65535, 255
party = []


def numbers(rest):
    """The space-separated numbers after the command letter, or None if any word is not a number up to 4294967295."""
    out = []
    for word in rest.split(" "):
        if word == "":
            continue
        if not re.fullmatch(r"[0-9]+", word) or int(word) > 0xFFFFFFFF:
            return None
        out.append(int(word))
    return out


def command(line):
    if line in ("h", "t", "p"):
        if line == "h":
            for c in party:
                if c["hp_cur"] < c["hp_max"]:
                    c["hp_cur"] += 1
            return "healed"
        if line == "t":
            return f"total xp {sum(c['xp'] for c in party)}"
        if not party:
            return "the party is empty"
        return "\n".join(f"{i}: xp {c['xp']} hp {c['hp_cur']}/{c['hp_max']} level {c['level']}" for i, c in enumerate(party))
    if len(line) < 2 or line[0] not in "ax" or line[1] != " ":
        return "unknown command"
    nums = numbers(line[2:])
    if nums is None:
        return "unknown command"
    if line[0] == "x":
        if len(nums) != 1:
            return "unknown command"
        if nums[0] >= len(party):
            return "no such index"
        party[nums[0]] = party[-1]      # the last one moves into the hole
        party.pop()
        return f"removed index {nums[0]}"
    if len(nums) != 4:
        return "unknown command"
    xp, hp_max, hp_cur, level = nums
    if xp > XP_MAX or hp_max > HP_LIMIT or hp_cur > hp_max or level == 0 or level > LEVEL_LIMIT:
        return "bad values"
    if len(party) >= CAPACITY:
        return "party is full"
    party.append({"xp": xp, "hp_max": hp_max, "hp_cur": hp_cur, "level": level})
    return f"added as index {len(party) - 1}"


for raw in sys.stdin.read().split("\n")[:-1] if sys.stdin else []:
    print(command(raw))
