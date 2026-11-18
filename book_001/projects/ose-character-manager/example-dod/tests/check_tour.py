#!/usr/bin/env python3
"""check_tour.py - the facts the chapter states about the program's memory and control flow, checked on the real program:
  * the party is seven columns (vecs); each column's storage is one page-sized block from the allocator (header of 16 bytes,
    so the pointer ends in 0x010), in an anonymous read-write mapping, away from the program's own sections and from the stack;
  * party: 4 characters, capacity 4 in every column (element sizes 4, 2, 2, 33, 1, 1, 6); adding a fifth doubles every capacity to 8;
  * the name index (Chapter 17) is one more block from the allocator: 4 entries in 16 slots of 8 bytes at the start, still 16 after a
    fifth character, doubling to 32 slots when the thirteenth entry would make it more than three quarters full;
  * the undo stack is a graveyard party (seven columns) plus a vec of 4-byte indexes: empty (no storage at all) until something is removed;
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

COLS = ["party." + c for c in memmap.COLUMNS]
SIZES = (4, 2, 2, 33, 1, 1, 6)
maps, sym, vecs = memmap.snapshot(prog, [])
rg = regions(maps)
check([vecs[c][2:] for c in COLS] == [(4, 4, e) for e in SIZES], "at start: the party has 4 characters in seven columns of element sizes 4, 2, 2, 33, 1, 1, 6, each of capacity 4",
      str([vecs[c] for c in COLS]))
homes = []
for c in COLS:
    data = vecs[c][1]
    homes.append(([r for r in rg if r[0] <= data < r[1]][0], data))
check(all(d & 0xfff == 0x010 and h[3] == "" and h[2] == "rw-p" and h[0] <= d - 16 and d - 16 - h[0] == (d - 16) // 4096 * 4096 - h[0] for h, d in homes),
      "each column's storage is inside an anonymous rw mapping, and the pointer is 16 bytes (the allocator's header) past a page boundary", str(homes[0]))
pages = sorted((d - 16) // 4096 for _, d in homes)
check(len(set(pages)) == 7 and pages[-1] - pages[0] == 6,
      "...the seven columns are seven different pages; the kernel merged the seven neighbouring one-page mappings into one region", str(pages))
stack = [r for r in rg if r[3] == "[stack]"][0]
check(all(not (h[0] <= sym["_start"] < h[1]) and h != stack and d < 0x7ffe00000000 for h, d in homes), "...none of them in the program's sections or the stack")
ix = vecs["index"]
ixhome = [r for r in rg if r[0] <= ix[1] < r[1]][0]
check(ix[2:] == (4, 16, 8) and ix[1] & 0xfff == 0x010 and ixhome[2] == "rw-p" and ixhome[3] == "" and (ix[1] - 16) // 4096 not in pages,
      "the name index: 4 entries in 16 slots of 8 bytes, in its own page of the allocator (an eighth page, in an anonymous rw mapping)", str(ix))
GCOLS = ["grave." + c for c in memmap.COLUMNS]
check(all(vecs[c][1] == 0 and vecs[c][2] == 0 for c in GCOLS + ["grave_from"]) and vecs["grave_from"][4] == 4 and [vecs[c][4] for c in GCOLS] == list(SIZES),
      "the undo stack (graveyard: seven columns and a vec of 4-byte indexes) starts empty with no storage", str([vecs[c] for c in GCOLS]))
check(all(sym[s] < 0x10000000 for s in ("party", "grave", "grave_from", "choice")), "party, grave, grave_from and choice are in the program's own .bss (low, fixed addresses)")
text = [r for r in rg if r[0] <= sym["_start"] < r[1]][0]
check(text[2] == "r-xp", "the code is mapped read+execute, not writable", str(text))

maps, sym, vecs = memmap.snapshot(prog, ["7", "Pip"])
check([vecs[c][2:4] for c in COLS] == [(5, 8)] * 7, "after adding a fifth character every column's capacity doubled to 8", str([vecs[c] for c in COLS]))
check(vecs["index"][2:] == (5, 16, 8), "...and the name index has 5 entries in the same 16 slots", str(vecs["index"]))
maps, sym, vecs = memmap.snapshot(prog, sum([["7", f"Adventurer {i}"] for i in range(1, 10)], []))
check(vecs["index"][2:] == (13, 32, 8) and vecs["index"][1] != 0, "after the thirteenth character the name index has doubled to 32 slots (13 entries is more than three quarters of 16)", str(vecs["index"]))
maps, sym, vecs = memmap.snapshot(prog, ["r", "Pip Underbough"])
check(vecs["index"][2] == 3, "...and 3 entries in the name index")
check(all(vecs[c][2] == 3 for c in COLS) and all(vecs[c][2] == 1 and vecs[c][1] != 0 for c in GCOLS + ["grave_from"]), "after removing one: every party column has 3, every graveyard column and the index vec have 1 entry (storage appeared)", str(vecs))

funcs, calls, order = callgraph.parse()
for a, b in [("_start", "parse_args"), ("_start", "load_path"), ("load_party", "load_path"), ("load_path", "parse_save"), ("load_path", "file_load"),
             ("remove_character", "cols_append_from"), ("remove_character", "party_remove"), ("undo_remove", "cols_insert_from"), ("cols_append_from", "vec_push"), ("vec_push", "vec_reserve"), ("vec_reserve", "mem_resize"),
             ("mem_resize", "mem_alloc"), ("write_buf", "write_all"), ("parse_args", "usage_error")]:
    check(b in calls.get(a, []), f"call graph: {a} calls {b}")
check(sorted(callgraph.__dict__["parse"]()[1]["mem_alloc"]) == [], "call graph: mem_alloc calls no other function (it makes system calls)")
sys.exit(1 if fails else 0)
