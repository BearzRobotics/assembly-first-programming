#!/usr/bin/env python3
"""challenge-poison-model.py - an independent model of challenge-poison.asm. Characters are dictionaries with a plain
`poisoned` flag (the design the chapter argues against, which makes it a good model: it cannot get the index wrong)."""
import re
import sys

CAPACITY, XP_MAX, HP_LIMIT, LEVEL_LIMIT = 64, 16777215, 65535, 255
party = []


def numbers(rest):
    out = []
    for word in rest.split(" "):
        if word == "":
            continue
        if not re.fullmatch(r"[0-9]+", word) or int(word) > 0xFFFFFFFF:
            return None
        out.append(int(word))
    return out


def command(line):
    if line in ("h", "t", "p", "k"):
        if line == "h":
            for c in party:
                if c["hp_cur"] < c["hp_max"]:
                    c["hp_cur"] += 1
            return "healed"
        if line == "t":
            return f"total xp {sum(c['xp'] for c in party)}"
        if line == "k":
            sick = [c for c in party if c["poisoned"]]
            for c in sick:
                c["hp_cur"] = max(c["hp_cur"] - 1, 0)
            return f"ticked {len(sick)}"
        if not party:
            return "the party is empty"
        return "\n".join(f"{i}: xp {c['xp']} hp {c['hp_cur']}/{c['hp_max']} level {c['level']}" + (" poisoned" if c["poisoned"] else "")
                         for i, c in enumerate(party))
    if len(line) < 2 or line[0] not in "axs" or line[1] != " ":
        return "unknown command"
    nums = numbers(line[2:])
    if nums is None:
        return "unknown command"
    if line[0] in "xs":
        if len(nums) != 1:
            return "unknown command"
        if nums[0] >= len(party):
            return "no such index"
        if line[0] == "s":
            if party[nums[0]]["poisoned"]:
                return "already poisoned"
            party[nums[0]]["poisoned"] = True
            return f"poisoned index {nums[0]}"
        party[nums[0]] = party[-1]
        party.pop()
        return f"removed index {nums[0]}"
    if len(nums) != 4:
        return "unknown command"
    xp, hp_max, hp_cur, level = nums
    if xp > XP_MAX or hp_max > HP_LIMIT or hp_cur > hp_max or level == 0 or level > LEVEL_LIMIT:
        return "bad values"
    if len(party) >= CAPACITY:
        return "party is full"
    party.append({"xp": xp, "hp_max": hp_max, "hp_cur": hp_cur, "level": level, "poisoned": False})
    return f"added as index {len(party) - 1}"


for raw in sys.stdin.read().split("\n")[:-1]:
    print(command(raw))
