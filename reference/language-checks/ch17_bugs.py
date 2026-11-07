# Chapter 17: Python reports an uncaught bug as a traceback, and faulthandler even catches a real crash.
import sys
which = int(sys.argv[1]) if len(sys.argv) > 1 else 0
table = [10, 20, 30]
if which == 0:
    print(table[3])                          # IndexError: the traceback names the line
else:
    import ctypes
    ctypes.string_at(0)                      # reading address 0: a genuine SIGSEGV; run with  python3 -X faulthandler
