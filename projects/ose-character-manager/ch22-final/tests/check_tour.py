#!/usr/bin/env python3
"""check_tour.py - the facts the chapter states about the program's memory and control flow, checked on the real program:
  * the party's storage is one page-sized block from the allocator (header of 16 bytes, so the pointer ends in 0x010),
    in an anonymous read-write mapping, away from the program's own sections and from the stack;
  * party: 4 characters of 52 bytes, capacity 4; adding a fifth doubles the capacity to 8;
  * the undo stack is empty (no storage at all) until something is removed, then holds 56-byte entries;
  * the call graph read from the source has the edges the chapter draws."""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tour"))
import memmap, callgraph
prog = os.path.abspath(sys.argv[1]); fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra)); fails += not ok
def regions(maps): return memmap.describe(maps, None, None)

maps, sym, vecs = memmap.snapshot(prog, [])
rg = regions(maps)
_, data, length, cap, elem = vecs["party"]
home = [r for r in rg if r[0] <= data < r[1]][0]
check((length, cap, elem) == (4, 4, 52), "at start: party has 4 characters of 52 bytes in a vec of capacity 4", str(vecs["party"]))
check(data & 0xfff == 0x010 and home[3] == "" and home[2] == "rw-p" and home[1] - home[0] == 4096 and home[0] == data - 16,
      "the storage is an anonymous rw page; the pointer is 16 bytes (the allocator's header) past its start", str(home))
stack = [r for r in rg if r[3] == "[stack]"][0]
check(not (home[0] <= sym["_start"] < home[1]) and home != stack and data < 0x7ffe00000000, "...and it is not in the program's sections or the stack")
check(vecs["undo"][1] == 0 and vecs["undo"][2] == 0 and vecs["undo"][4] == 56, "the undo stack starts empty with no storage, entries of 56 bytes", str(vecs["undo"]))
check(all(sym[s] < 0x10000000 for s in ("party", "undo", "choice")), "party, undo and choice are in the program's own .bss (low, fixed addresses)")
text = [r for r in rg if r[0] <= sym["_start"] < r[1]][0]
check(text[2] == "r-xp", "the code is mapped read+execute, not writable", str(text))

maps, sym, vecs = memmap.snapshot(prog, ["7", "Pip"])
check(vecs["party"][2:] == (5, 8, 52), "after adding a fifth character the capacity doubled to 8", str(vecs["party"]))
maps, sym, vecs = memmap.snapshot(prog, ["r", "Pip Underbough"])
check(vecs["party"][2] == 3 and vecs["undo"][2:] == (1, 4, 56) and vecs["undo"][1] != 0, "after removing one: party 3, undo stack 1 entry (storage appeared)", str(vecs))

funcs, calls, order = callgraph.parse()
for a, b in [("_start", "parse_args"), ("_start", "load_path"), ("load_party", "load_path"), ("load_path", "parse_save"), ("load_path", "file_load"),
             ("remove_character", "vec_push"), ("undo_remove", "vec_insert"), ("vec_push", "vec_reserve"), ("vec_reserve", "mem_resize"),
             ("mem_resize", "mem_alloc"), ("write_buf", "write_all"), ("parse_args", "usage_error")]:
    check(b in calls.get(a, []), f"call graph: {a} calls {b}")
check(sorted(callgraph.__dict__["parse"]()[1]["mem_alloc"]) == [], "call graph: mem_alloc calls no other function (it makes system calls)")
sys.exit(1 if fails else 0)
