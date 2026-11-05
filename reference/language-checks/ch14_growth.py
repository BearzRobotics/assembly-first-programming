# Chapter 14: how a Python list grows (sys.getsizeof includes the list's slot array).
import sys
a = []
last = sys.getsizeof(a)
out = [f"{len(a)}:{last}"]
for i in range(1, 41):
    a.append(i)
    s = sys.getsizeof(a)
    if s != last:
        out.append(f"{len(a)}:{s}")
        last = s
print("Python list: size in bytes after the append that changed it (len:bytes):", " ".join(out))
