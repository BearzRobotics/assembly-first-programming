#!/usr/bin/env python3
"""provlog.py - a provenance log for a clean-room project: who looked at what, when, and what the file was (by hash).

  provlog.py LOG add ROLE ACTION KIND PATH [NOTE...]    append one record (PATH is hashed now)
  provlog.py LOG list                                    print the records
  provlog.py LOG verify                                  re-hash every recorded file: OK, CHANGED or MISSING; exit 1 if any is not OK
  provlog.py LOG audit                                   check the rules below; exit 1 on a violation

ROLE is analyst, implementer or reviewer. ACTION is observed, read, wrote, promoted or reviewed.
KIND is binary, transcript, disassembly, decompilation, notes, spec, code or public-doc.
The record also carries a date: today, or the value of PROV_DATE (so that the book's pinned output is repeatable).

Rules (audit): an implementer may only READ kinds `spec` and `public-doc`, and may only WRITE `code`.
A `spec` must have been promoted by an analyst, and a reviewer must have reviewed it, before an implementer reads it.
These are the rules of Chapter 28, in the smallest form that a program can check."""
import datetime
import hashlib
import json
import os
import sys

ROLES = ("analyst", "implementer", "reviewer")
ACTIONS = ("observed", "read", "wrote", "promoted", "reviewed")
KINDS = ("binary", "transcript", "disassembly", "decompilation", "notes", "spec", "code", "public-doc")


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def load(log):
    if not os.path.exists(log):
        return []
    return [json.loads(l) for l in open(log) if l.strip()]


def add(log, role, action, kind, path, note):
    if role not in ROLES or action not in ACTIONS or kind not in KINDS:
        sys.exit(f"provlog: role {ROLES}, action {ACTIONS}, kind {KINDS}")
    base = os.path.dirname(os.path.abspath(log))
    full = os.path.join(base, path)
    if not os.path.isfile(full):
        sys.exit(f"provlog: no such file: {path}")
    rec = {"n": len(load(log)) + 1, "date": os.environ.get("PROV_DATE") or datetime.date.today().isoformat(), "role": role,
           "action": action, "kind": kind, "path": path, "sha256": sha(full), "note": " ".join(note)}
    with open(log, "a") as f:
        f.write(json.dumps(rec, sort_keys=True) + "\n")


def listing(log):
    for r in load(log):
        print(f"{r['n']:>3} {r['date']} {r['role']:<11} {r['action']:<8} {r['kind']:<13} {r['sha256'][:12]}  {r['path']}"
              + (f"  # {r['note']}" if r["note"] else ""))


def verify(log):
    base = os.path.dirname(os.path.abspath(log))
    bad = 0
    for r in load(log):
        full = os.path.join(base, r["path"])
        if not os.path.exists(full):
            state = "MISSING"
        else:
            state = "OK" if sha(full) == r["sha256"] else "CHANGED"
        if state != "OK":
            bad += 1
        print(f"{state:<8} {r['n']:>3} {r['path']}")
    return 1 if bad else 0


def audit(log):
    recs = load(log)
    problems = []
    promoted = {}
    reviewed = set()
    for r in recs:
        who, act, kind, h = r["role"], r["action"], r["kind"], r["sha256"]
        if act == "promoted":
            if who != "analyst":
                problems.append(f"record {r['n']}: only an analyst promotes a document ({who})")
            promoted[h] = r["n"]
        if act == "reviewed" and who == "reviewer":
            reviewed.add(h)
        if who == "implementer":
            if act == "read" and kind not in ("spec", "public-doc"):
                problems.append(f"record {r['n']}: the implementer read a {kind} ({r['path']})")
            if act == "read" and kind == "spec":
                if h not in promoted:
                    problems.append(f"record {r['n']}: the implementer read a spec that was never promoted ({r['path']})")
                elif h not in reviewed:
                    problems.append(f"record {r['n']}: the implementer read a spec nobody reviewed ({r['path']})")
            if act == "wrote" and kind != "code":
                problems.append(f"record {r['n']}: the implementer wrote a {kind} ({r['path']})")
            if act in ("observed", "promoted"):
                problems.append(f"record {r['n']}: the implementer {act} something ({r['path']}): that is the analyst's job")
    for p in problems:
        print("VIOLATION", p)
    if not problems:
        print(f"audit: {len(recs)} records, no violations")
    return 1 if problems else 0


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    log, cmd, rest = argv[0], argv[1], argv[2:]
    if cmd == "add" and len(rest) >= 4:
        add(log, *rest[:4], rest[4:])
        return 0
    if cmd == "list":
        listing(log)
        return 0
    if cmd == "verify":
        return verify(log)
    if cmd == "audit":
        return audit(log)
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
