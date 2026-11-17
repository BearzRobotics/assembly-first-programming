#!/usr/bin/env python3
"""check_abi.py - audit: does every function of the OSE library obey the System V convention (Chapters 9 and 25)?
Each function is called through abi_check (chapters/25-c-ffi/abi_check.asm), which puts sentinel values in rbx, rbp,
r12-r15 and reports which of them the function changed. A deliberately wrong function must be reported (the control)."""
import ctypes, os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
LIB = os.path.join(HERE, "..", "..", "lib")
tmp = tempfile.mkdtemp()
def run(cmd): subprocess.run(cmd, check=True, capture_output=True)
run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-I", LIB, "-o", tmp + "/lib.o", HERE + "/abi_audit_lib.asm"])
run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", "-o", tmp + "/chk.o", ROOT + "/chapters/25-c-ffi/abi_check.asm"])
run(["clang", "-shared", "-o", tmp + "/libaudit.so", tmp + "/lib.o", tmp + "/chk.o"])
so = ctypes.CDLL(tmp + "/libaudit.so")
so.abi_check.restype = ctypes.c_uint
so.abi_check.argtypes = [ctypes.c_void_p] + [ctypes.c_long] * 3
for n in ("mem_alloc", "vec_get", "vec_push", "file_load", "errno_name"):
    getattr(so, n).restype = ctypes.c_void_p
fn = lambda name: ctypes.cast(getattr(so, name), ctypes.c_void_p).value
fails = 0
def audit(name, a=0, b=0, c=0, expect=0):
    global fails
    mask = so.abi_check(fn(name), a, b, c)
    ok = mask == expect
    fails += not ok
    print(("pass  " if ok else "FAIL  ") + f"{name}: callee-saved registers {'preserved' if mask == 0 else 'CHANGED, mask %d' % mask}")

devnull = os.open(os.devnull, os.O_WRONLY); saved = os.dup(1)
text = ctypes.create_string_buffer(b"1234")
buf = ctypes.create_string_buffer(256)
vec = ctypes.create_string_buffer(64); hm = ctypes.create_string_buffer(64); elem = ctypes.create_string_buffer(8)
path = ctypes.create_string_buffer(os.path.join(tmp, "x.txt").encode())
open(os.path.join(tmp, "x.txt"), "w").write("hello\n")
blk = so.mem_alloc(100)
saved2 = os.dup(2)
os.dup2(devnull, 1); os.dup2(devnull, 2)         # the printing functions write to descriptors 1 and 2: send them away
try:
    results = []
    def a(*args, **kw): results.append((args, kw))
    # io
    a("strlen", ctypes.addressof(text)); a("write_buf", ctypes.addressof(text), 4); a("write_z", ctypes.addressof(text))
    a("write_num", 4294967295); a("write_num_pad", 7, 5); a("parse_uint", ctypes.addressof(text), 4); a("parse_uint", ctypes.addressof(text), 0)
    # random
    a("rng_seed_system"); a("rng_seed", 99); a("rng_next32"); a("rng_uniform", 6); a("roll_dice", 3, 6)
    # heap
    a("mem_alloc", 100); a("mem_usable", blk); a("mem_resize", blk, 5000)
    # file
    a("file_open", ctypes.addressof(path), 0); a("file_close", 99); a("write_all", 1, ctypes.addressof(text), 4)
    a("file_load", ctypes.addressof(path)); a("errno_name", 2); a("write_err_num", 5)
    out = []
    for args, kw in results:
        mask = so.abi_check(fn(args[0]), *([int(x) for x in args[1:]] + [0] * (3 - len(args[1:]))))
        out.append((args[0], mask))
    # vec: needs a state sequence, each function called once through abi_check
    so.vec_init.argtypes = [ctypes.c_void_p, ctypes.c_int]; so.vec_init(ctypes.addressof(vec), 8)
    for name, x in (("vec_push", (ctypes.addressof(vec), ctypes.addressof(elem), 0)), ("vec_push", (ctypes.addressof(vec), ctypes.addressof(elem), 0)),
                    ("vec_get", (ctypes.addressof(vec), 0, 0)), ("vec_insert", (ctypes.addressof(vec), 0, ctypes.addressof(elem))),
                    ("vec_remove", (ctypes.addressof(vec), 0, 0)), ("vec_pop", (ctypes.addressof(vec), 0, 0)), ("vec_free", (ctypes.addressof(vec), 0, 0))):
        out.append((name, so.abi_check(fn(name), *x)))
    # hash (Chapter 17): the functions that take at most three arguments, in the order a table is used
    out.append(("hash_fnv1a", so.abi_check(fn("hash_fnv1a"), ctypes.addressof(text), 4, 0)))
    out.append(("hash_fnv1a_fold", so.abi_check(fn("hash_fnv1a_fold"), ctypes.addressof(text), 4, 0)))
    for name, x in (("hmap_init", (ctypes.addressof(hm), fn("strlen"), 0)), ("hmap_reserve", (ctypes.addressof(hm), 5, 0)),
                    ("hmap_insert", (ctypes.addressof(hm), 12345, 0)), ("hmap_insert", (ctypes.addressof(hm), 777, 1)),
                    ("hmap_shift", (ctypes.addressof(hm), 1, 1)), ("hmap_clear", (ctypes.addressof(hm), 0, 0)), ("hmap_free", (ctypes.addressof(hm), 0, 0))):
        out.append((name, so.abi_check(fn(name), *x)))
    bad = so.abi_check(fn("deliberately_bad"), 0, 0, 0)
finally:
    os.dup2(saved, 1); os.dup2(saved2, 2)
for name, mask in out:
    ok = mask == 0; fails += not ok
    print(("pass  " if ok else "FAIL  ") + f"{name}: callee-saved registers {'preserved' if ok else 'CHANGED, mask %s' % mask}")
ok = bad == 1; fails += not ok
print(("pass  " if ok else "FAIL  ") + f"control: deliberately_bad is reported (mask {bad}: bit 0 = rbx)")
print(f"{len([o for o in out if o[1] == 0])} library calls audited")
sys.exit(1 if fails else 0)
