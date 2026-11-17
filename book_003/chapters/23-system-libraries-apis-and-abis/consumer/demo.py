#!/usr/bin/env python3
"""demo.py - libtab from Python with ctypes.  There is no header here: the ABI is written out BY HAND (names, argument types, struct layout)."""
import ctypes
import sys

lib = ctypes.CDLL(sys.argv[1])
VISIT = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p)


class Stats(ctypes.Structure):            # written from the 1.0 / 1.1 header: two 32-bit fields
    _fields_ = [("entries", ctypes.c_uint32), ("bytes", ctypes.c_uint32)]


lib.tab_version.restype = ctypes.c_char_p
lib.tab_strerror.restype = ctypes.c_char_p
lib.tab_strerror.argtypes = [ctypes.c_int]
lib.tab_open.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
lib.tab_put.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p]
lib.tab_get.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_char_p)]
lib.tab_foreach.argtypes = [ctypes.c_void_p, VISIT, ctypes.c_void_p]
lib.tab_stats_get.argtypes = [ctypes.c_void_p, ctypes.POINTER(Stats)]
lib.tab_close.argtypes = [ctypes.c_void_p]

print("libtab", lib.tab_version().decode())
t = ctypes.c_void_p()
assert lib.tab_open(None, ctypes.byref(t)) == 0
for k, v in (("colour", "green"), ("shape", "round")):
    lib.tab_put(t, k.encode(), v.encode())
val = ctypes.c_char_p()
rc = lib.tab_get(t, b"colour", ctypes.byref(val))
print("get colour:", val.value.decode(), "(" + lib.tab_strerror(rc).decode() + ")")   # copy NOW: the pointer is borrowed
seen = []
cb = VISIT(lambda k, v, u: seen.append((k.decode(), v.decode())) or 0)                # keep `cb` alive while the library may call it
lib.tab_foreach(t, cb, None)
print("visited:", seen)
st = Stats()
lib.tab_stats_get(t, ctypes.byref(st))
print("stats:", st.entries, "entries,", st.bytes, "bytes")
lib.tab_close(t)
