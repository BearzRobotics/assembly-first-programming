#!/usr/bin/env python3
"""cr_init.py PROJECT - create the directory skeleton of a clean-room project (Chapter 29).

   PROJECT/
     BOUNDARY.md            the boundary statement (Chapter 28, section 28.7); must be complete before work starts
     provenance.jsonl       the provenance log (created by provlog.py on first use)
     analysis/              ROOM A: the subject, transcripts, disassembly, notes, DRAFTS of the specification
       subject/ transcripts/ disasm/ notes/ drafts/
     spec/                  THE AIRLOCK: only files that passed `airlock.py promote` and were signed by a reviewer
     public/                public documents the implementer may read (RFCs, manual pages): copies, with their source in SOURCES.txt
     impl/                  ROOM B: the implementer's code and tests (the implementer works in an EXPORT of this, see airlock.py export)
     review/                review reports (review.py)
Existing files are never overwritten."""
import os
import shutil
import sys

DIRS = ["analysis/subject", "analysis/transcripts", "analysis/disasm", "analysis/notes", "analysis/drafts", "spec", "public", "impl", "review"]


def main(argv):
    if len(argv) != 1:
        print(__doc__)
        return 2
    root = argv[0]
    for d in DIRS:
        os.makedirs(os.path.join(root, d), exist_ok=True)
    here = os.path.dirname(os.path.abspath(__file__))
    tmpl = os.path.join(here, "..", "28-clean-room-principles", "boundary-template.md")
    dest = os.path.join(root, "BOUNDARY.md")
    if not os.path.exists(dest):
        shutil.copy(tmpl, dest)
    src = os.path.join(root, "public", "SOURCES.txt")
    if not os.path.exists(src):
        open(src, "w").write("# one line per public document: file, where it came from, date\n")
    print(f"created {root} ({len(DIRS)} directories, BOUNDARY.md from the template)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
