# Handoff checklist (analyst -> implementer)

Before anything crosses the wall, tick every line. A line you cannot tick is a reason to stop and write it in the provenance log.

- [ ] The package contains exactly: `spec.md` and `vectors.tsv`. Nothing else: no notes, no screenshots, no decompiler output, no source, no half-sentences like "see the code".
- [ ] Every rule in `spec.md` cites experiments (E..) that exist in the analyst's provenance log.
- [ ] `vectors.tsv` was produced from those experiments (inputs and what the original did), not from anyone's idea of what it should do.
- [ ] `spec.md` does not contain text copied from a decompilation or the source (run `kit/copycheck.py` on it against any such material you have).
- [ ] The implementer has not run the original program. If they must reproduce something, they ask the analyst in writing, and the answer becomes a spec rule (log it).
- [ ] The handoff is entered in the provenance log: who, what, which version, when (use the log's sequence number, not a clock).
