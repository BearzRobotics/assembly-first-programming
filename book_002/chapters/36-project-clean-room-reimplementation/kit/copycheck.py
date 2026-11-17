#!/usr/bin/env python3
"""copycheck.py REFERENCE CANDIDATE [--threshold PERCENT] - a mechanical check for accidental copying (standard library only).
Both files are cut into tokens (identifiers are all treated as the same token ID, numbers as NUM, strings as STR, so renaming variables does not hide a copy;
comments are dropped), the candidate is cut into overlapping runs of 8 tokens, and the check reports which share of them also occurs in the reference, and the longest run of tokens
the two files have in common. Exit status 1 when the share reaches THRESHOLD (default 20) or the longest shared run reaches 40 tokens.
What it does NOT do: it cannot show that an implementation is independent, and a pass is not legal advice. It finds copied code; it cannot find copied ideas.
Use it on the reference material the implementer must never have seen: the original's source (when you have it), a decompiler's output, a disassembly."""
import re, sys

C_KEYWORDS = {"if", "else", "for", "while", "do", "return", "break", "continue", "switch", "case", "default", "struct", "typedef", "static", "const", "int", "char", "void",
              "unsigned", "long", "short", "sizeof", "goto", "def", "class", "import", "from", "in", "not", "and", "or", "elif", "lambda", "with", "as", "None", "True", "False"}
TOKEN = re.compile(r'''/\*.*?\*/|//[^\n]*|\#[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[A-Za-z_]\w*|\d[\w.]*|==|!=|<=|>=|&&|\|\||->|\+\+|--|<<|>>|[^\s\w]''', re.S)


def tokens(path, lines=None):
    out = []
    text = open(path, encoding="utf-8", errors="replace").read()
    for m in TOKEN.finditer(text):
        t = m.group(0)
        if t.startswith(("/*", "//", "#")):
            continue
        if lines is not None:
            lines.append(text.count("\n", 0, m.start()) + 1)
        if t[0] in "\"'":
            out.append("STR")
        elif t[0].isdigit():
            out.append("NUM")
        elif re.match(r"[A-Za-z_]", t):
            out.append(t if t in C_KEYWORDS else "ID")
        else:
            out.append(t)
    return out


def main(argv):
    thr = 20.0
    if "--threshold" in argv:
        i = argv.index("--threshold"); thr = float(argv[i + 1]); del argv[i:i + 2]
    if len(argv) != 2:
        sys.exit(__doc__)
    cl = []
    ref, cand = tokens(argv[0]), tokens(argv[1], cl)
    K = 8
    ref_set = {tuple(ref[i:i + K]) for i in range(len(ref) - K + 1)}
    cand_sh = [tuple(cand[i:i + K]) for i in range(len(cand) - K + 1)]
    hit = sum(1 for s in cand_sh if s in ref_set)
    pct = 100.0 * hit / max(1, len(cand_sh))
    # longest common run of tokens (dynamic programming over the two token lists, kept small by hashing the first token)
    pos = {}
    for i, t in enumerate(ref):
        pos.setdefault(t, []).append(i)
    best, prev, best_end = 0, {}, 0
    for j, t in enumerate(cand):
        cur = {}
        for i in pos.get(t, ()):
            L = prev.get(i - 1, 0) + 1
            cur[i] = L
            if L > best:
                best, best_end = L, j
        prev = cur
    print(f"copycheck: candidate {len(cand)} tokens, {len(cand_sh)} runs of {K}; {hit} also in the reference ({pct:.1f} %); longest shared run {best} tokens; threshold {thr:g} % / 40 tokens")
    if best >= 10:
        print(f"copycheck: the longest shared run is in the candidate's lines {cl[best_end - best + 1]}-{cl[best_end]}")
    bad = pct >= thr or best >= 40
    print("copycheck:", "SUSPICIOUS: look at what is shared" if bad else "no mechanical sign of copying")
    return 1 if bad else 0


sys.exit(main(sys.argv[1:]))
