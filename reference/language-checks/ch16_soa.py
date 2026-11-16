# Chapter 16: a list of objects against columns. Python's list of objects is the slowest "array of structures" there is:
# each object is separate memory and each field is another object. The standard-library array module stores plain numbers
# side by side, one column of C unsigned ints.
import array, sys, time
N = 1_000_000
class Character:
    __slots__ = ("xp", "hp_max", "hp_cur", "level")
    def __init__(self, xp): self.xp, self.hp_max, self.hp_cur, self.level = xp, 0, 0, 1
objs = [Character(i & 1023) for i in range(N)]
col = array.array("I", (i & 1023 for i in range(N)))
print(f"Python: one object is {sys.getsizeof(objs[0])} bytes (plus the int in each field); the column is {col.itemsize} bytes per value")
t = time.perf_counter(); total = sum(o.xp for o in objs); a = time.perf_counter() - t
print(f"Python: list of objects, total xp {total}: {a * 1000:.0f} ms")
t = time.perf_counter(); total = sum(col); b = time.perf_counter() - t
print(f"Python: array('I') column, total xp {total}: {b * 1000:.0f} ms")
