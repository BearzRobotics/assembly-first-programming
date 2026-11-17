"""model.py - the specification of ztimer as a short Python program.  The acceptance test feeds the same commands to the C driver
(which links a library under test) and to this model, and compares the output line by line.  If the model and the library disagree,
one of them is wrong: and the model is 40 lines you can read."""


class Model:
    def __init__(self):
        self.cap = 0
        self.timers = []      # every timer ever added: dicts with deadline, seq, user, alive
        self.handles = []     # the timers that were added with a handle, in order: `cancel K` means handles[K]
        self.seq = 0

    def alive(self):
        return [t for t in self.timers if t["alive"]]

    def run(self, line):
        w = line.split()
        c = w[0]
        if c == "init":
            self.cap, self.timers, self.handles, self.seq = int(w[1]), [], [], 0
            return "ok" if self.cap >= 1 else "fail"
        if c in ("add", "addn"):
            if len(self.alive()) == self.cap:
                return f"{c} full"
            t = {"deadline": int(w[1]), "seq": self.seq, "user": int(w[2]), "alive": True}
            self.timers.append(t)
            self.seq += 1
            if c == "addn":
                return "addn ok"
            self.handles.append(t)
            return f"add ok {len(self.handles) - 1}"
        if c == "cancel":
            t = self.handles[int(w[1])]
            if not t["alive"]:
                return "cancel stale"
            t["alive"] = False
            return "cancel ok"
        if c in ("pop", "drain"):
            now = int(w[1])
            out = []
            while True:
                due = [t for t in self.alive() if t["deadline"] <= now]
                if not due:
                    break
                first = min(due, key=lambda t: (t["deadline"], t["seq"]))
                first["alive"] = False
                out.append(first["user"])
                if c == "pop":
                    return f"pop {out[0]}"
            return "pop none" if c == "pop" else "drain" + "".join(f" {u}" for u in out)
        if c == "next":
            a = self.alive()
            return f"next {min((t['deadline'], t['seq']) for t in a)[0]}" if a else "next none"
        if c == "count":
            return f"count {len(self.alive())}"
        raise SystemExit("unknown command " + c)
