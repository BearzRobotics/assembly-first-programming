# Appendix O — Clean-Room Provenance Record

A record of how an independent implementation was produced: the boundaries of the project, who may see what, a log of every source of information, the observations, the versions of the specification handed over, the implementer's declaration, and a review. It documents a *process*; it is not legal advice and no document makes a process lawful. Chapters 28 and 29 (clean-room principles and workflow) explain how to use it, and Chapter 32 covers the legal and ethical limits. Keep it from the first day: a record written afterwards from memory is worth much less.

The template below is also kept as a plain file, [templates/clean-room-provenance-record.md](../templates/clean-room-provenance-record.md), to copy into your own project; the two are identical (the test compares them). Fill the blanks (`____`) and delete rows you do not need; do not delete a section, write "none" instead, so that a reader can tell a section that was considered from one that was forgotten.

<!-- listing: ../../../templates/clean-room-provenance-record.md -->
```text
# Clean-room provenance record

Project: ____________   Record kept by: ____________   Opened: ____-__-__

This record states how an independent implementation was produced. It is evidence of a process;
it is not a legal opinion and does not by itself show that the process was lawful (see the legal
chapter of the book and take professional advice before relying on it).

## 1. Purpose and boundaries

- What behavior is being reproduced (one paragraph, specific and bounded): ____________
- Why an independent implementation is wanted (interoperability, preservation, replacement):
  ____________
- What is out of scope: ____________
- The program under study: name ____________  version ____________  SHA-256 ____________
- How the program was obtained and on what terms (licence, agreement, purchase): ____________

## 2. Roles

| Role | Person or session | Allowed to see |
|-|-|-|
| Analyst: studies the original, writes the specification | | original program, docs, behavior |
| Implementer: writes new code from the specification | | specification, public standards, own tests |
| Reviewer: checks the specification and the result | | specification, new code, test results |

Not allowed to see: the implementer must not see the original program's code, disassembly,
decompiler output or analyst notes (list anything further here): ____________

If one person plays more than one role, say so here and describe what separates the phases (a
time gap, a record of what was forgotten, a different workstation).

## 3. Source log

Every piece of information that entered the specification, with where it came from.

| Id | Date | Information | Source (observation or public document) | Terms | By | Spec section |
|-|-|-|-|-|-|-|
| | | | | | | |

Forbidden inputs (never used, and how this was checked): leaked source code, confidential
documents, disassembly or decompiler output given to the implementer, other implementations'
code: ____________

## 4. Observations

| Id | Date | Experiment (exact command, input) | Result (exact output, file) | Repeatable? |
|-|-|-|-|-|
| | | | | |

## 5. Specification versions and handoff

| Version | Date | SHA-256 of the specification file | Changes | Passed to the implementer on |
|-|-|-|-|-|
| | | | | |

Questions from the implementer and the answers (every answer becomes a change to the
specification, not a private message):

| Date | Question | Answer, as a specification change (version) |
|-|-|-|
| | | |

## 6. Implementation record

- Language, tools and libraries used (with licences): ____________
- Repository and commit history (the history is part of the evidence: no code copied in from
  elsewhere): ____________
- Implementer's declaration: "I wrote this code from the specification and public documentation.
  I did not read the original program's code, disassembly or decompiler output." Name
  ____________  Date ____________

## 7. Review

- [ ] Every statement in the specification cites an observation or a public source.
- [ ] No identifier, comment, string table, error message or data table in the new code is
  copied from the original (compare them).
- [ ] Constants that are facts (a magic number, a field offset) are in the specification;
  constants that are expression (a clever algorithm, a table of tuned values) are not copied but
  derived or independently chosen.
- [ ] The tests come from the specification and from observed behavior, not from the original's
  own test suite.
- [ ] Differences from the original are listed in section 9.

Reviewer: ____________   Date: ____________   Conclusion: ____________

## 8. Differences from the original and known limits

| Behavior | Original | New implementation | Reason |
|-|-|-|-|
| | | | |
```
