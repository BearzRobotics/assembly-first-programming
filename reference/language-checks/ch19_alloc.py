# Chapter 19 in Python: memory is the interpreter's job, so the lesson here is the HANDLE. A list of slots plus a generation per slot.
class Pool:
    def __init__(self): self.vals, self.gens, self.free = [], [], []
    def insert(self, v):
        if self.free:
            i = self.free.pop(); self.vals[i] = v; self.gens[i] += 1
        else:
            i = len(self.vals); self.vals.append(v); self.gens.append(1)
        return (i, self.gens[i])
    def get(self, h):
        i, g = h
        return self.vals[i] if i < len(self.vals) and g % 2 == 1 and self.gens[i] == g else None
    def remove(self, h):
        if self.get(h) is None: return False
        self.vals[h[0]] = None; self.gens[h[0]] += 1; self.free.append(h[0]); return True

p = Pool()
a = p.insert("Brannoc"); p.remove(a)
b = p.insert("Pip")
print(f"Python pool: a = {a}, b = {b}; get(a) = {p.get(a)!r}, get(b) = {p.get(b)!r}")
print(f"Python: removing a stale handle again returns {p.remove(a)}")
