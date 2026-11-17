# Chapter 17: Python's dict is a hash table that keeps INSERTION ORDER. Like the OSE design it is two structures: a compact array of
# entries (hash, key, value) in insertion order, and a small sparse index of slot numbers that points into it (the same split as
# "the table is only an index, the data is in columns"). hash() of a str is randomized per process; hash() of a small int is itself.
import subprocess, sys

d = {}
for k in ["pear", "apple", "plum", "fig", "cherry"]:
    d[k] = len(k)
print("Python: dict order is insertion order:", list(d))
del d["apple"]
d["kiwi"] = 4
print("Python: after deleting apple and adding kiwi:", list(d), "(the new key goes last: nothing was shifted into the hole)")
print("Python: hash(7) =", hash(7), "and hash(-1) =", hash(-1), "(-1 is reserved for errors, so it becomes -2)")
outs = {subprocess.run([sys.executable, "-I", "-c", "print(hash('key1'))"], capture_output=True, text=True, env={"PYTHONHASHSEED": s}).stdout.strip()
        for s in ("1", "2", "3")}
print("Python: hash('key1') in three processes with different seeds gave", len(outs), "different values (a defense against attacks, see 17.7)")
sizes, last = [], None
x = {}
for n in range(0, 200):
    if n:
        x[n] = n
    sz = sys.getsizeof(x)
    if sz != last:
        sizes.append(n)
        last = sz
print("Python: the dict's memory grows when it holds", sizes[1:10], "... entries (it resizes before it is full: about two thirds)")
