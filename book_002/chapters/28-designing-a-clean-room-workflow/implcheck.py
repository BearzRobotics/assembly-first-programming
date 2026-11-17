#!/usr/bin/env python3
"""implcheck.py PROJECT-OR-PACKAGE IMPL_DIR [--subject DIR] [--analysis DIR]

Prove, as far as a program can, that the implementer's directory holds no analysed material. Five checks:

  1. copies: no file in IMPL_DIR is byte-identical to a file in the analysis room (by sha256) or is a copy of a subject file
  2. disassembly: no line looks like disassembly (an `address: bytes` line, or an instruction such as `mov rax, rbx`)
  3. decompiler names: no FUN_..., DAT_..., uVar1, param_1, local_55, undefined8, and no "WARNING: Removing unreachable block"
  4. subject bytes: no run of 12 or more bytes written as hex (`de ad be ef ...`, `\\xde\\xad...`, `0xde, 0xad, ...`, `bytes.fromhex("...")`)
     occurs in any subject binary: that is a pasted signature, or a pasted table
  5. subject strings: no string LITERAL of 16 or more characters in the implementer's code occurs in the subject binary unless the
     same text occurs in the specification or the public documents: a message you could only know from the binary is not an observation

Where the room names come from: --subject (default PROJECT/analysis/subject) and --analysis (default PROJECT/analysis); for an exported
package there is no analysis room, and checks 1 and 4 and 5 need the project's directories: run this on the project, with IMPL_DIR pointing
at the implementer's directory (the exported package's impl/ or the project's impl/).
Exit status: 0 clean, 1 if any check found something."""
import hashlib
import os
import re
import sys

DISASM_ADDR = re.compile(r'^\s*[0-9a-f]{4,}:\s+(?:[0-9a-f]{2}\s+)+', re.M)
INSN = re.compile(r'^\s*(?:[#*/]*\s*)?(?:[0-9a-f]+:\s+)?(?:endbr64\b|ret\b|leave\b|(?:mov|movabs|movzx|lea|cmp|test|xor|add|sub|cmove|cmovne)\s+[\[\]a-z0-9_,+* ]+,|(?:push|pop)\s+[a-z0-9]+\b|(?:call|jmp)\s+[0-9a-f]{4,})', re.M)
ARTEFACT = re.compile(r'(?:\b(?:FUN|DAT|LAB|PTR|SUB)_[0-9a-fA-F]{4,}|\b(?:[uilcsbp]|pc|pb|pu|pv|pp)Var\d+|\bparam_\d+|\blocal_[0-9a-fA-F]+|\bundefined\d?\b|WARNING: Removing unreachable)')
HEXRUN = re.compile(r'(?:(?:\\x|0x|\b)[0-9a-fA-F]{2}(?:[ ,:\-]|\\x|,\s*0x)?){12,}')
CONTIG = re.compile(r'\b(?:[0-9a-fA-F]{2}){12,}\b')
LITERAL = re.compile(r'"((?:\\.|[^"\\\n]){16,})"|\'((?:\\.|[^\'\\\n]){16,})\'')


def files_under(d):
    for root, _, names in os.walk(d):
        for n in sorted(names):
            yield os.path.join(root, n)


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def text_of(p):
    try:
        return open(p, encoding="utf-8").read()
    except (UnicodeDecodeError, OSError):
        return None


def hex_bytes(s):
    pairs = re.findall(r'(?:\\x|0x|\b)([0-9a-fA-F]{2})(?![0-9a-fA-F])', s)
    return bytes(int(p, 16) for p in pairs)


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    opts = {argv[i]: argv[i + 1] for i in range(len(argv) - 1) if argv[i].startswith("--")}
    if len(args) - len(opts) != 2:
        print(__doc__)
        return 2
    project, impl = [a for a in args if a not in opts.values()][:2]
    subject = opts.get("--subject", os.path.join(project, "analysis", "subject"))
    analysis = opts.get("--analysis", os.path.join(project, "analysis"))
    allowed_text = ""
    for d in ("spec", "public"):
        for f in files_under(os.path.join(project, d)):
            t = text_of(f)
            if t:
                allowed_text += t + "\n"
    subj = [(f, open(f, "rb").read()) for f in files_under(subject)]
    analysis_hashes = {sha(f): f for f in files_under(analysis)}
    found = []
    for f in sorted(files_under(impl)):
        rel = os.path.relpath(f, impl)
        h = sha(f)
        if h in analysis_hashes and os.path.getsize(f) > 0:
            found.append(f"copy: {rel} is identical to {os.path.relpath(analysis_hashes[h], project)}")
        text = text_of(f)
        if text is None:
            data = open(f, "rb").read()
            for sf, sd in subj:
                if len(data) >= 64 and data[:64] in sd:
                    found.append(f"copy: {rel} contains bytes of the subject {os.path.basename(sf)}")
            continue
        lines = {}
        for rx, what in ((DISASM_ADDR, "address and bytes"), (INSN, "instruction")):
            for m in rx.finditer(text):
                lines.setdefault(text.count(chr(10), 0, m.start()) + 1, (what, re.sub(r'\s+', ' ', m.group(0).strip())[:40]))
        if lines:
            first = min(lines)
            found.append(f"disassembly: {rel}: {len(lines)} line(s) that look like disassembly, the first at line {first}: {lines[first][1].expandtabs(1)}")
        names = sorted(set(ARTEFACT.findall(text)))
        if names:
            found.append(f"decompiler names: {rel}: {', '.join(names[:8])}" + (" ..." if len(names) > 8 else ""))
        runs = [(m.start(), hex_bytes(m.group(0))) for m in HEXRUN.finditer(text)]
        runs += [(m.start(), bytes.fromhex(m.group(0))) for m in CONTIG.finditer(text)]
        for start, run in runs:
            for k in range(0, max(0, len(run) - 11)):
                window = run[k:k + 12]
                hit = [os.path.basename(sf) for sf, sd in subj if window in sd]
                if hit:
                    found.append(f"subject bytes: {rel}:{text.count(chr(10), 0, start) + 1}: 12+ bytes that occur in {hit[0]}: {window.hex(' ')}")
                    break
        for m in LITERAL.finditer(text):
            lit = m.group(1) or m.group(2)
            try:
                lit = lit.encode("latin-1", "backslashreplace").decode("unicode_escape").strip()
            except (UnicodeDecodeError, ValueError):
                pass
            if len(lit) < 16 or lit in allowed_text:
                continue
            raw = lit.encode("utf-8", "ignore")
            hit = [os.path.basename(sf) for sf, sd in subj if raw in sd]
            if hit:
                found.append(f"subject string: {rel}:{text.count(chr(10), 0, m.start()) + 1}: \"{lit}\" occurs in {hit[0]} and in no allowed document")
    for line in found:
        print(line)
    print(f"implcheck: {impl}: clean" if not found else f"implcheck: {impl}: {len(found)} finding(s)")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
