#!/usr/bin/env python3
"""gen_prog.py - a random Tiny program generator that is also an independent model of the language.

The generator builds a program as Python data, prints it as Tiny source, and evaluates it itself with the semantics the chapter
specifies (64-bit two's-complement wrap-around, truncating division, && and || short-circuit, comparisons give 0 or 1).
`python3 gen_prog.py SEED` prints the source; `--expect` prints the expected output instead. The model shares no code with zc."""
import random
import sys

MASK = (1 << 64) - 1


def wrap(x):
    x &= MASK
    return x - (1 << 64) if x >> 63 else x


def tdiv(a, b):                      # truncating division, like idiv
    q = abs(a) // abs(b)
    return -q if (a < 0) != (b < 0) else q


def tmod(a, b):
    return a - tdiv(a, b) * b


class Budget(Exception):
    pass


# expressions: ("int", n) ("var", name) ("neg", e) ("not", e) ("bin", op, l, r) ("and", l, r) ("or", l, r) ("call", f, [args])
def show(e):
    k = e[0]
    if k == "int":
        return str(e[1])
    if k == "var":
        return e[1]
    if k == "neg":
        return "(-" + show(e[1]) + ")"
    if k == "not":
        return "(!" + show(e[1]) + ")"
    if k == "bin":
        return "(" + show(e[2]) + " " + e[1] + " " + show(e[3]) + ")"
    if k == "and":
        return "(" + show(e[1]) + " && " + show(e[2]) + ")"
    if k == "or":
        return "(" + show(e[1]) + " || " + show(e[2]) + ")"
    return e[1] + "(" + ", ".join(show(a) for a in e[2]) + ")"


class Model:
    def __init__(self, funcs, budget=400000):
        self.funcs = funcs
        self.budget = budget
        self.out = []

    def tick(self):
        self.budget -= 1
        if self.budget < 0:
            raise Budget()

    def ev(self, e, env):
        self.tick()
        k = e[0]
        if k == "int":
            return e[1]
        if k == "var":
            return env[e[1]]
        if k == "neg":
            return wrap(-self.ev(e[1], env))
        if k == "not":
            return int(self.ev(e[1], env) == 0)
        if k == "and":
            return int(self.ev(e[1], env) != 0 and self.ev(e[2], env) != 0)
        if k == "or":
            return int(self.ev(e[1], env) != 0 or self.ev(e[2], env) != 0)
        if k == "call":
            args = [self.ev(a, env) for a in e[2]]
            params, body = self.funcs[e[1]]
            return self.run(body, dict(zip(params, args)))[1]
        op, a, b = e[1], self.ev(e[2], env), self.ev(e[3], env)
        if op == "+":
            return wrap(a + b)
        if op == "-":
            return wrap(a - b)
        if op == "*":
            return wrap(a * b)
        if op == "/":
            return wrap(tdiv(a, b))
        if op == "%":
            return wrap(tmod(a, b))
        return int({"<": a < b, "<=": a <= b, ">": a > b, ">=": a >= b, "==": a == b, "!=": a != b}[op])

    # statements: ("let", n, e) ("set", n, e) ("print", e) ("expr", e) ("if", c, then, else) ("while", c, body) ("ret", e)
    def run(self, body, env):
        for s in body:
            self.tick()
            k = s[0]
            if k in ("let", "set"):
                env[s[1]] = self.ev(s[2], env)
            elif k == "print":
                self.out.append(self.ev(s[1], env))
            elif k == "expr":
                self.ev(s[1], env)
            elif k == "ret":
                return True, self.ev(s[1], env)
            elif k == "if":
                done, v = self.run(s[2] if self.ev(s[1], env) != 0 else s[3], env)
                if done:
                    return True, v
            elif k == "while":
                while self.ev(s[1], env) != 0:
                    done, v = self.run(s[2], env)
                    if done:
                        return True, v
        return False, 0


def render(body, depth=1):
    pad = "    " * depth
    lines = []
    for s in body:
        k = s[0]
        if k == "let":
            lines.append(f"{pad}let {s[1]} = {show(s[2])};")
        elif k == "set":
            lines.append(f"{pad}{s[1]} = {show(s[2])};")
        elif k == "print":
            lines.append(f"{pad}print({show(s[1])});")
        elif k == "expr":
            lines.append(f"{pad}{show(s[1])};")
        elif k == "ret":
            lines.append(f"{pad}return {show(s[1])};")
        elif k == "if":
            lines.append(f"{pad}if ({show(s[1])}) {{")
            lines += render(s[2], depth + 1)
            if s[3]:
                lines.append(f"{pad}}} else {{")
                lines += render(s[3], depth + 1)
            lines.append(f"{pad}}}")
        elif k == "while":
            lines.append(f"{pad}while ({show(s[1])}) {{")
            lines += render(s[2], depth + 1)
            lines.append(f"{pad}}}")
    return lines


class Gen:
    def __init__(self, rng):
        self.r = rng
        self.nvar = 0
        self.funcs = {}          # name -> (params, body); only earlier functions can be called

    def lit(self):
        r = self.r
        c = r.random()
        if c < 0.55:
            return ("int", r.randint(0, 20))
        if c < 0.85:
            return ("int", r.randint(0, 100000))
        return ("int", r.choice([2**31 - 1, 2**31, 2**40 + 7, 2**62 + 12345, 2**63 - 1]))

    def expr(self, env, depth):
        r = self.r
        if depth <= 0 or r.random() < 0.25:
            return ("var", r.choice(env)) if env and r.random() < 0.7 else self.lit()
        c = r.random()
        if c < 0.50:
            return ("bin", r.choice(["+", "-", "*", "+", "-"]), self.expr(env, depth - 1), self.expr(env, depth - 1))
        if c < 0.62:
            d = self.expr(env, depth - 1)       # x*x+1 is never 0 and never -1 (mod 2^64), so division cannot trap
            return ("bin", r.choice(["/", "%"]), self.expr(env, depth - 1), ("bin", "+", ("bin", "*", d, d), ("int", 1)))
        if c < 0.74:
            return ("bin", r.choice(["<", "<=", ">", ">=", "==", "!="]), self.expr(env, depth - 1), self.expr(env, depth - 1))
        if c < 0.80:
            return ("neg", self.expr(env, depth - 1))
        if c < 0.85:
            return ("not", self.expr(env, depth - 1))
        if c < 0.91:
            return (r.choice(["and", "or"]), self.expr(env, depth - 1), self.expr(env, depth - 1))
        if self.funcs:
            f = r.choice(list(self.funcs))
            return ("call", f, [self.expr(env, depth - 1) for _ in self.funcs[f][0]])
        return self.lit()

    def block(self, env, depth, n, in_func):
        r = self.r
        body, env = [], list(env)
        for _ in range(n):
            c = r.random()
            if c < 0.30 or not env:
                name = f"v{self.nvar}"
                self.nvar += 1
                body.append(("let", name, self.expr(env, 3)))
                env.append(name)
            elif c < 0.45:
                body.append(("set", r.choice(env), self.expr(env, 3)))
            elif c < 0.60:
                body.append(("print", self.expr(env, 3)))
            elif c < 0.72 and depth > 0:
                body.append(("if", self.expr(env, 2), self.block(env, depth - 1, r.randint(1, 3), in_func),
                             self.block(env, depth - 1, r.randint(0, 2), in_func) if r.random() < 0.6 else []))
            elif c < 0.84 and depth > 0:
                cn = f"c{self.nvar}"
                self.nvar += 1
                bound = r.randint(1, 8)
                inner = self.block(env, depth - 1, r.randint(1, 3), in_func)
                body.append(("let", cn, ("int", 0)))
                body.append(("while", ("bin", "<", ("var", cn), ("int", bound)), inner + [("set", cn, ("bin", "+", ("var", cn), ("int", 1)))]))
            elif c < 0.90 and in_func and depth > 0:
                body.append(("if", self.expr(env, 2), [("ret", self.expr(env, 2))], []))
            else:
                body.append(("print", self.expr(env, 2)))
        return body

    def program(self):
        r = self.r
        for i in range(r.randint(0, 3)):
            params = [f"p{j}" for j in range(r.randint(0, 3))]
            body = self.block(params, 1, r.randint(1, 4), True)
            body.append(("ret", self.expr(params + [s[1] for s in body if s[0] == "let"], 2)))
            self.funcs[f"f{i}"] = (params, body)
        main = self.block([], 2, r.randint(4, 9), False)
        return self.funcs, main


def make(seed):
    """Return (source, expected output) for this seed, or None when the program is too long-running for the model's budget."""
    for attempt in range(20):
        g = Gen(random.Random(seed * 1000 + attempt))
        funcs, main = g.program()
        m = Model(funcs)
        try:
            m.run(main, {})
        except Budget:
            continue
        src = []
        for name, (params, body) in funcs.items():
            src.append(f"fn {name}({', '.join(params)}) {{")
            src += render(body)
            src.append("}")
        src += render(main, 0)
        return "\n".join(src) + "\n", "".join(f"{v}\n" for v in m.out)
    return None


if __name__ == "__main__":
    seed = int(sys.argv[1])
    got = make(seed)
    if got is None:
        sys.exit("no program within the budget")
    sys.stdout.write(got[1] if "--expect" in sys.argv else got[0])
