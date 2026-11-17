#!/usr/bin/env python3
"""check_controls.py - the tests of Chapter 20 must be able to FAIL.

Each control copies the library, plants ONE small bug in the copy, builds the harness against the broken copy, and runs the
same fuzz comparison `make test` uses. The control passes only if the comparison fails (a different answer, a crash, or a
hang). A test that cannot fail proves nothing.   Run from this directory:  python3 -I check_controls.py
"""
import os
import shutil
import subprocess
import sys
import tempfile

LIB = "../../projects/ose-character-manager/lib"

# (name, library file, text to replace, replacement, program, fuzz script, model script, fuzz arguments)
CONTROLS = [
    ("insertion sort stops on equal elements instead of sliding past them (still sorts; the comparison count changes)",
     "sort_functions.inc", "    jbe   .Linsertion_u32_place     # the left neighbour", "    jb    .Linsertion_u32_place     # the left neighbour",
     "sorts", "fuzz_sorts.py", "model_sorts.py", ["{seed}", "300"]),
    ("merge sort takes the right element on a tie (the sort is no longer stable)",
     "sort_functions.inc", "    jg    .Lmerge_two_right         # i sorts after j", "    jge   .Lmerge_two_right         # i sorts after j",
     "sorts", "fuzz_sorts.py", "model_sorts.py", ["{seed}", "300"]),
    ("quicksort skips the third comparison of the median of three (it still sorts; the pivot is not the median)",
     "sort_functions.inc", "    cmp   esi, eax\n    jae   .Lquick_range_m3", "    cmp   esi, eax\n    jmp   .Lquick_range_m3",
     "sorts", "fuzz_sorts.py", "model_sorts.py", ["{seed}", "300"]),
    ("counting sort fills each value's slots downwards instead of upwards",
     "sort_functions.inc", "    mov   [r8 + rdx*4], ecx         # idx[slot] = i\n    inc   dword ptr [rsp + rax*4]", "    mov   [r8 + rdx*4], ecx         # idx[slot] = i\n    dec   dword ptr [rsp + rax*4]",
     "sorts", "fuzz_sorts.py", "model_sorts.py", ["{seed}", "300"]),
    ("lower_bound goes right on an equal element (it becomes upper_bound)",
     "sort_functions.inc", "    jae   .Llower_bound_u32_left    # array[mid] >= key", "    ja    .Llower_bound_u32_left    # array[mid] >= key",
     "sorts", "fuzz_sorts.py", "model_sorts.py", ["{seed}", "300"]),
    ("bitset_insert_at forgets the bit that falls off the top of a word (SHLD becomes SHL)",
     "bitset_functions.inc", "    shld  r8, r9, 1", "    shl   r8, 1",
     "bits", "fuzz_bits.py", "model_bits.py", ["{seed}", "800"]),
    ("bitset_remove_at forgets the bit that falls into the top of the word below (SHRD becomes SHR)",
     "bitset_functions.inc", ".Lbitset_remove_at_last:\n    shrd  rax, r9, 1", ".Lbitset_remove_at_last:\n    shr   rax, 1",
     "bits", "fuzz_bits.py", "model_bits.py", ["{seed}", "800"]),
    ("bitset_next does not mask off the bits below `from` in the first word",
     "bitset_functions.inc", "    shl   rax, cl                   # a mask of the bits at or above `from`", "    shl   rax, 0                    # a mask of the bits at or above `from`",
     "bits", "fuzz_bits.py", "model_bits.py", ["{seed}", "800"]),
]


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=30, **kw)


failed = 0
for name, libfile, old, new, prog, fuzz, model, fargs in CONTROLS:
    tmp = tempfile.mkdtemp(prefix="control_")
    try:
        shutil.copytree(LIB, os.path.join(tmp, "lib"))
        path = os.path.join(tmp, "lib", libfile)
        text = open(path).read()
        if text.count(old) != 1:
            print(f"FAIL  control cannot be planted ({text.count(old)} matches): {name}")
            failed += 1
            continue
        open(path, "w").write(text.replace(old, new))
        obj, exe = os.path.join(tmp, prog + ".o"), os.path.join(tmp, prog)
        r = run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-g", "-I", os.path.join(tmp, "lib") + "/", "-o", obj, prog + ".asm"])
        if r.returncode:
            print(f"FAIL  control does not assemble: {name}\n{r.stderr}")
            failed += 1
            continue
        run(["ld", "-o", exe, obj])
        caught = False
        for seed in (1, 2, 3):
            data = run([sys.executable, "-I", fuzz] + [a.format(seed=seed) for a in fargs]).stdout
            want = run([sys.executable, "-I", model], input=data).stdout
            try:
                got = subprocess.run([exe], input=data, capture_output=True, text=True, timeout=10).stdout
            except subprocess.TimeoutExpired:
                caught = True
                break
            if got != want:
                caught = True
                break
        if caught:
            print(f"pass  control caught: {name}")
        else:
            print(f"FAIL  control NOT caught: {name}")
            failed += 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
sys.exit(1 if failed else 0)
