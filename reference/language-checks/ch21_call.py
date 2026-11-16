# ch21_call.py: Python calling the assembly functions of mathlib.asm through ctypes (a shared library built from the
# same object file). The declarations (argtypes, restype) ARE the contract: Python cannot read the assembly.
import ctypes
import sys

lib = ctypes.CDLL(sys.argv[1])

class MinMax(ctypes.Structure):
    _fields_ = [("min", ctypes.c_long), ("max", ctypes.c_long)]

lib.sum_ints.argtypes = [ctypes.POINTER(ctypes.c_int), ctypes.c_size_t]
lib.sum_ints.restype = ctypes.c_long
lib.clamp.argtypes = [ctypes.c_int] * 3
lib.clamp.restype = ctypes.c_int
lib.min_max.argtypes = [ctypes.POINTER(ctypes.c_long), ctypes.c_size_t]
lib.min_max.restype = MinMax

scores = (ctypes.c_int * 7)(14, 9, 17, 3, 12, 18, 8)
big = (ctypes.c_long * 4)(40, -7, 1_000_000_000_000, 5)
print("sum_ints =", lib.sum_ints(scores, 7))
print("clamp(25,3,18) =", lib.clamp(25, 3, 18))
mm = lib.min_max(big, 4)
print("min_max =", mm.min, "..", mm.max)

# What an incomplete declaration does: ctypes assumes every function returns a 32-bit int.
huge = (ctypes.c_int * 3)(2_000_000_000, 2_000_000_000, 2_000_000_000)
print("sum_ints of three 2e9 values, declared correctly:", lib.sum_ints(huge, 3))
del lib.sum_ints.restype
print("... with the default restype (int): ", lib.sum_ints(huge, 3))
