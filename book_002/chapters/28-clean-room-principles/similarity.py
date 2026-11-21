#!/usr/bin/env python3
"""similarity.py REFERENCE CANDIDATE... [--k N] [--functions] [--allow FILE]

Is this candidate's code shaped like the REFERENCE (the decompiler output, or any text the implementer must not have seen)?

Three independent signals, none of them a verdict:
  1. decompiler artefacts: names a person would never choose (FUN_00101380, DAT_..., LAB_..., uVar1, param_2, local_55, undefined8)
     and Ghidra's "/* WARNING" comments;
  2. structural overlap: both texts are turned into tokens with every identifier replaced by ID (so renaming a variable hides nothing),
     comments removed; the score is the share of the candidate's K-token windows ("shingles") that also occur in the reference;
  3. shared literals: numbers of five or more hex digits (or eight or more decimal digits) that appear in both texts and are not on the allow list of public constants
     (the CRC-32 polynomial is public: it comes from RFC 1952 and zlib, not from the program under study).
--functions adds one line per function of the candidate. The score is evidence to look at, not proof of copying and not proof of innocence.
Exit status 0 always (this is a measuring tool)."""
import os
import re
import sys

KEYWORDS = {"if", "else", "while", "for", "do", "return", "goto", "break", "continue", "switch", "case", "default", "struct", "static",
            "const", "unsigned", "int", "long", "char", "void", "sizeof", "typedef", "def", "in", "not", "and", "or", "import",
            "from", "with", "as", "try", "except", "lambda", "class", "None", "True", "False", "is", "elif", "pass", "while"}
TOKEN = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|0[xX][0-9a-fA-F]+[uUlL]*|\d+[uUlL]*|[A-Za-z_]\w*|<<=|>>=|->|<<|>>|<=|>=|==|!=|&&|\|\||\+\+|--|[-+*/%&|^~!<>=?:;,.(){}\[\]]')
ARTEFACT = re.compile(r'\b(?:(?:FUN|DAT|LAB|PTR|SUB|UNK|EXT)_[0-9a-fA-F]{4,}|(?:[uilcsbp]|pc|pb|pu|pv|pp|pF)Var\d*(?:_\d+)?|param_\d+|'
                      r'local_[0-9a-fA-F]+|in_[A-Z]+|unaff_\w+|extraout_\w+|undefined\d?)\b')
GHIDRA_COMMENT = re.compile(r'/\*\s*WARNING:')


def strip_comments(text, path):
    if path.endswith(".py"):
        return re.sub(r'#[^\n]*', '', text)
    text = re.sub(r'/\*.*?\*/', ' ', text, flags=re.S)
    return re.sub(r'//[^\n]*', '', text)


def tokens(text, path):
    out = []
    for t in TOKEN.findall(strip_comments(text, path)):
        if t[0] in "\"'":
            out.append("STR")
        elif re.match(r'[A-Za-z_]', t):
            out.append(t if t in KEYWORDS else "ID")
        else:
            out.append(t.lower())
    return out


def shingles(toks, k):
    return {tuple(toks[i:i + k]) for i in range(len(toks) - k + 1)}


def literals(text, path, allow):
    """numbers of five or more hex digits, or eight or more decimal digits, as integers (the allowed ones removed)"""
    body = strip_comments(text, path)
    found = {int(m, 16) for m in re.findall(r'\b0[xX]([0-9a-fA-F]{5,})', body)}
    found |= {int(m) for m in re.findall(r'\b(\d{8,})[uUlL]*\b', body)}
    return found - allow


def load_allow(path):
    allow = set()
    if path and os.path.exists(path):
        for line in open(path):
            line = line.split("#")[0].strip()
            if line:
                allow.add(int(line.split()[0], 0))
    return allow


def split_functions(text, path):
    """crude: top-level C functions (brace matching) or Python defs; returns [(name, text)]"""
    if path.endswith(".py"):
        parts = re.split(r'(?m)^(?=def )', text)
        return [(re.match(r'def (\w+)', p).group(1), p) for p in parts if p.startswith("def ")]
    out, depth, start, head_from = [], 0, None, 0
    s = strip_comments(text, path)
    for i, ch in enumerate(s):
        if ch == "{":
            if depth == 0:
                start = i
                head = s[head_from:i]
                m = re.findall(r'(\w+)\s*\([^()]*\)\s*$', head.strip())
                name = m[-1] if m else "?"
                begin = head_from
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                out.append((name, s[begin:i + 1]))
                head_from = i + 1
        elif ch == ";" and depth == 0:
            head_from = i + 1
    return out


def main(argv):
    k = 8
    allow_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "public-constants.txt")
    per_function = False
    args = []
    it = iter(argv)
    for a in it:
        if a == "--k":
            k = int(next(it))
        elif a == "--allow":
            allow_file = next(it)
        elif a == "--functions":
            per_function = True
        else:
            args.append(a)
    ref_path, cands = args[0], args[1:]
    ref = open(ref_path, encoding="utf-8", errors="replace").read()
    ref_sh = shingles(tokens(ref, ref_path), k)
    ref_lit = literals(ref, ref_path, set())
    allow = load_allow(allow_file)
    print(f"reference {os.path.basename(ref_path)}: {len(ref_sh)} distinct {k}-token windows")
    print(f"{'candidate':<18} {'windows':>7} {'shared':>6} {'overlap':>8}  {'artefacts':>9}  shared non-public literals")
    for c in cands:
        text = open(c, encoding="utf-8", errors="replace").read()
        toks = tokens(text, c)
        sh = shingles(toks, k)
        shared = len(sh & ref_sh)
        art = ARTEFACT.findall(strip_comments(text, c)) + GHIDRA_COMMENT.findall(text)
        lits = sorted(literals(text, c, allow) & ref_lit)
        pct = f"{100.0 * shared / len(sh):.1f}%" if sh else "n/a"
        print(f"{os.path.basename(c):<18} {len(sh):>7} {shared:>6} {pct:>8}  {len(art):>9}  {', '.join(str(x) for x in lits) or '-'}")
        if per_function:
            for name, body in split_functions(text, c):
                fs = shingles(tokens(body, c), k)
                fshared = len(fs & ref_sh)
                fa = len(ARTEFACT.findall(body))
                fp = f"{100.0 * fshared / len(fs):.0f}%" if fs else "n/a"
                print(f"    {name:<24} {len(fs):>5} windows {fshared:>4} shared {fp:>5}  artefacts {fa}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
