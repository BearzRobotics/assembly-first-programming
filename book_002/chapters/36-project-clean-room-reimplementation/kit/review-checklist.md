# Provenance review checklist (reviewer)

The reviewer reads the logs, not the code first. Each answer is yes, no (with the log row), or cannot tell (a finding).

1. Does every analyst row say how the fact was obtained (experiment with the exact command, disassembly, documentation), and can the experiment be re-run?
2. Does every spec rule cite evidence, and is every experiment used by at least one rule or marked as noise?
3. Does the implementer's log contain only the spec and the vectors as sources? Any row that says "binary", "disassembly", "decompiler", "source", or "I looked at how it works" is a failure.
4. Were all questions from the implementer to the analyst answered in the spec (new rule), not in a side channel?
5. Does `kit/copycheck.py` show no sign of copying between the implementation and every piece of original material the analyst saw?
6. Did the differential test run on inputs the vectors did not contain, and are the deviations either fixed or in the deviation list with a reason?
7. Does the package say what a clean-room process does NOT guarantee: that the result is legal in a given place, that the idea is not protected, that the process was followed honestly?
