#!/usr/bin/env python3
"""airlock.py - the only way a document leaves the analysis room.

  airlock.py lint FILE                  check one draft: print what would stop it, exit 1 if anything
  airlock.py promote PROJECT DRAFT      lint the draft (a path under PROJECT/analysis/drafts/); if clean, copy it to PROJECT/spec/
                                        and log "analyst promoted spec"; refuse otherwise
  airlock.py sign PROJECT NAME [NOTE..] log "reviewer reviewed spec" for spec/NAME (its current hash)
  airlock.py export PROJECT DEST        build the implementer's package in DEST: the spec files that are promoted AND reviewed AND
                                        unchanged since, the public documents, BOUNDARY.md, and an empty impl/; nothing else

What the lint refuses (a specification states behaviour; it does not quote the program):
  - disassembly: `addr: bytes` lines and lines that are instructions (mov rax, ...), because that is the authors' code in another notation
  - decompiler names: FUN_..., DAT_..., uVar1, param_1, local_..., undefined8
  - program addresses: 0x followed by six or more hex digits (a spec may show short byte values and sample outputs)
  - names of the room: a path that starts with analysis/
  - the words of the subject's internals when a list of `internal-names.txt` exists next to the draft (one name per line)
The lint is a net with holes: a person can still describe the structure of the code in prose. The reviewer's job is to read for that."""
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROVLOG = os.path.join(HERE, "..", "28-clean-room-principles", "provlog.py")

DISASM_ADDR = re.compile(r'^\s*[0-9a-f]{4,}:\s+(?:[0-9a-f]{2}\s+){1,}', re.M)
INSN = re.compile(r'^\s*(?:[0-9a-f]+:\s+)?(?:endbr64|ret|leave|nop|(?:mov|movabs|movzx|lea|push|pop|cmp|test|xor|add|sub|call|jmp|je|jne|jg|jl|ja|jb|cmovne|cmove)\s+\S+)', re.M)
ARTEFACT = re.compile(r'\b(?:(?:FUN|DAT|LAB|PTR|SUB)_[0-9a-fA-F]{4,}|(?:[uilcsbp]|pc|pb|pu|pv|pp)Var\d+|param_\d+|local_[0-9a-fA-F]+|undefined\d?)\b')
ADDRESS = re.compile(r'\b0x[0-9a-fA-F]{6,}\b')
ROOMPATH = re.compile(r'\banalysis/')


def lint(path):
    text = open(path, encoding="utf-8", errors="replace").read()
    problems = []
    for name, rx in (("a disassembly line (address and bytes)", DISASM_ADDR), ("an instruction", INSN),
                     ("a decompiler name", ARTEFACT), ("a program address", ADDRESS), ("a path into the analysis room", ROOMPATH)):
        for m in rx.finditer(text):
            line = text.count("\n", 0, m.start()) + 1
            problems.append(f"line {line}: {name}: {re.sub(r'[ \t]+', ' ', m.group(0).strip())[:50]}")
    internal = os.path.join(os.path.dirname(os.path.abspath(path)), "internal-names.txt")
    if os.path.exists(internal):
        for name in [l.strip() for l in open(internal) if l.strip() and not l.startswith("#")]:
            for m in re.finditer(r'\b' + re.escape(name) + r'\b', text):
                problems.append(f"line {text.count(chr(10), 0, m.start()) + 1}: an internal name of the subject: {name}")
    return problems


def provlog(project, *args):
    log = os.path.join(project, "provenance.jsonl")
    subprocess.run([sys.executable, "-I", PROVLOG, log, "add", *args], check=True)


def sha(p):
    import hashlib
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def promoted_and_reviewed(project):
    """spec file name -> True when its CURRENT hash was promoted by an analyst and reviewed by a reviewer"""
    import json
    log = os.path.join(project, "provenance.jsonl")
    recs = [json.loads(l) for l in open(log)] if os.path.exists(log) else []
    prom = {r["sha256"] for r in recs if r["action"] == "promoted" and r["role"] == "analyst"}
    rev = {r["sha256"] for r in recs if r["action"] == "reviewed" and r["role"] == "reviewer"}
    out = {}
    spec = os.path.join(project, "spec")
    for n in sorted(os.listdir(spec)):
        h = sha(os.path.join(spec, n))
        out[n] = (h in prom, h in rev)
    return out


def main(argv):
    if not argv:
        print(__doc__)
        return 2
    cmd = argv[0]
    if cmd == "lint" and len(argv) == 2:
        pr = lint(argv[1])
        for p in pr:
            print(p)
        print("lint: clean" if not pr else f"lint: {len(pr)} problem(s)")
        return 1 if pr else 0
    if cmd == "promote" and len(argv) == 3:
        project, draft = argv[1], argv[2]
        pr = lint(draft)
        if pr:
            for p in pr:
                print(p)
            print(f"airlock: REFUSED {os.path.basename(draft)} ({len(pr)} problem(s))")
            return 1
        dest = os.path.join(project, "spec", os.path.basename(draft))
        shutil.copy(draft, dest)
        provlog(project, "analyst", "promoted", "spec", os.path.relpath(dest, project), "passed the lint")
        print(f"airlock: promoted {os.path.basename(draft)}")
        return 0
    if cmd == "sign" and len(argv) >= 3:
        project, name = argv[1], argv[2]
        provlog(project, "reviewer", "reviewed", "spec", os.path.join("spec", name), *argv[3:])
        print(f"airlock: {name} signed")
        return 0
    if cmd == "export" and len(argv) == 3:
        project, dest = argv[1], argv[2]
        state = promoted_and_reviewed(project)
        shutil.rmtree(dest, ignore_errors=True)
        os.makedirs(os.path.join(dest, "spec"))
        os.makedirs(os.path.join(dest, "impl"))
        sent = []
        for n, (p, r) in state.items():
            if p and r:
                shutil.copy(os.path.join(project, "spec", n), os.path.join(dest, "spec", n))
                sent.append(n)
            else:
                print(f"airlock: NOT exported spec/{n} (promoted={p}, reviewed={r})")
        shutil.copytree(os.path.join(project, "public"), os.path.join(dest, "public"))
        shutil.copy(os.path.join(project, "BOUNDARY.md"), dest)
        print(f"airlock: exported {len(sent)} spec file(s) {sent} + public/ + BOUNDARY.md to {dest}")
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
