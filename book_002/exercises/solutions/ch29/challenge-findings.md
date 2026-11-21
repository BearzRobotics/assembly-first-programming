# Chapter 29, independent challenge: an audit of out/challenge/

`python3 -I review.py out/challenge out/challenge/impl` says FAIL on four of the five checks. The four problems (the review's lines in brackets):

1. **The signed specification was edited after the signature** (`provenance: CHANGED 6, 7, 8 spec/range-spec-v0.md`, and `spec files: range-spec-v0.md: promoted=False, reviewed=False`). Someone appended rule R6 ("`-r` may be given
   twice; the later one is used") to `spec/` directly. *How a person causes it:* editing the file in the airlock's output instead of in the draft. *Recovery:* restore the signed file from `analysis/drafts/`, and put R6 in a **new**
   version (`range-spec-v0.1.md`) through lint, promote, sign, export; the implementer re-reads and the log shows it. (R6 may be true: the problem is the *path* it took.)
2. **A file in `spec/` that never went through the airlock** (`spec files: extra-hints.md: promoted=False, reviewed=False`). It says the tool "handles ranges for file:// URLs in a separate routine": a hint about the structure of the program.
   *Cause:* someone dropped a note in `spec/` "to be helpful". *Recovery:* remove it from the implementer's package (it was never exportable), and if the fact is observable, make it an observation (Chapter 30) and a rule.
3. **The implementer read the analyst's notes, logged as a "spec"** (`audit: VIOLATION record 11: the implementer read a spec that was never promoted (analysis/notes/range-notes.md)`). The kind label is false: the path is the analyst's
   notes, which hold names and addresses. *Cause:* a colleague "helped". *Recovery:* this implementer is contaminated by the notes; a new implementer starts from the package, and the log records why.
4. **The implementer's code has a message only the binary knows** (`impl: subject string: range_impl.py:23: "bad range specification" occurs in curl and in no allowed document`). *Cause:* a message the implementer could only have got from the binary
   or the notes (the notes mention it). *Recovery:* remove the branch (or make it an observed behaviour first: run the tool until it prints it, log the transcript, put it in the specification), and see problem 3.

**Not caught if the files had not been compared with the log:** problem 1, and the "CHANGED 10 impl/range_impl.py" line (the code was edited after it was logged): both are visible only because `provlog.py verify` re-hashes. Problem 3 is
visible in the log alone (an implementer record naming `analysis/`); `ex5-pathaudit.py` finds it by path. Problem 2 is only visible by listing `spec/` against the log.

**What I could not check:** whether the implementer saw anything else; whether the specification's rules R1-R5 are right (that is Chapter 30's test); whether the two reviewers were independent of the analyst. A report would say exactly that.
