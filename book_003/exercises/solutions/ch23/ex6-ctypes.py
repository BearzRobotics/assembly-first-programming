#!/usr/bin/env python3
"""ex6-ctypes.py LIB - exercise 6: the Python declaration of tab_stats, with 32-bit and with 64-bit fields, against one library.
Prints one line per declaration: what the library wrote and what Python read."""
import ctypes
import sys

lib = ctypes.CDLL(sys.argv[1])
lib.tab_open.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
lib.tab_put.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p]
lib.tab_close.argtypes = [ctypes.c_void_p]
lib.tab_version.restype = ctypes.c_char_p
GUARD = 0x1111111111111111


class Stats32(ctypes.Structure):
    _fields_ = [("entries", ctypes.c_uint32), ("bytes", ctypes.c_uint32)]


class Stats64(ctypes.Structure):
    _fields_ = [("entries", ctypes.c_uint64), ("bytes", ctypes.c_uint64)]


def frame(stats):                      # the statistics structure followed by a guard word, as in the C demo
    class Frame(ctypes.Structure):
        _fields_ = [("st", stats), ("guard", ctypes.c_uint64)]
    return Frame()


t = ctypes.c_void_p()
lib.tab_open(None, ctypes.byref(t))
lib.tab_put(t, b"k", b"value")
print("library", lib.tab_version().decode())
for name, cls in (("Stats32", Stats32), ("Stats64", Stats64)):
    f = frame(cls)
    f.guard = GUARD
    lib.tab_stats_get.argtypes = [ctypes.c_void_p, ctypes.POINTER(cls)]
    lib.tab_stats_get(t, ctypes.byref(f.st))
    print(f"{name}: entries {f.st.entries}, bytes {f.st.bytes}, guard {'intact' if f.guard == GUARD else hex(f.guard)}")
lib.tab_close(t)
