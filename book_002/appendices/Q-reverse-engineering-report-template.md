# Appendix Q — Reverse-Engineering Report Template

The structure of the final technical report of an investigation, as the capstone projects (Chapters 32 to 36) ask for it: the answer first, then scope, subject, environment, method, findings with their evidence, the structure of the program, recovered data structures, system interaction, surprises, limitations, open questions and an evidence index. A finding is a *claim with a way to check it*: if a reader cannot reproduce it from your row, it is not yet a finding, it is a hypothesis (say so in the status column). The table of data structures keeps a *revised when* column because layouts change as you read more code ([Appendix L](L-common-data-structures-in-binaries.md)).

The template below is also kept as a plain file, [templates/reverse-engineering-report-template.md](../templates/reverse-engineering-report-template.md), to copy into your own project; the two are identical (the test compares them). Fill the blanks (`____`) and delete rows you do not need; do not delete a section, write "none" instead, so that a reader can tell a section that was considered from one that was forgotten.

<!-- listing: ../../../templates/reverse-engineering-report-template.md -->
```text
# Reverse-engineering report: ____________

Author: ____________   Date: ____-__-__   Version of this report: ____

## 1. Summary

Three to six sentences: what was studied, the most important findings, and how sure you are. A
reader who stops here should have the answer.

## 2. Scope and questions

- The questions this investigation set out to answer (numbered): 1. ____________  2.
  ____________
- Authorization and conditions (who allowed it, what the licence says, what was out of bounds):
  ____________
- What was deliberately not examined: ____________

## 3. The subject

| Item | Value |
|-|-|
| File name |  |
| Size |  |
| SHA-256 |  |
| Format and architecture (`file` output) |  |
| Compiler or toolchain, if known (how it was determined) |  |
| Stripped? Packed? (how it was determined) |  |
| Where it came from |  |

## 4. Environment

Operating system and version: ____________   Virtual machine and isolation (network, snapshots):
____________

| Tool | Version | Used for |
|-|-|-|
| | | |

## 5. Method

The order of work, in a few sentences, and why: static first or dynamic first; what each step
was meant to settle.

## 6. Findings

One row per finding. A finding is a claim, with the evidence that supports it and a way for the
reader to check it.

| Id | Claim | Evidence (file, address, command, output) | Status | How to reproduce |
|-|-|-|-|-|
| F1 |  |  |  |  |

Status: **Verified** (static and dynamic evidence agree), **Static only**, **Dynamic only**,
**Hypothesis**.

## 7. Structure of the program

- Entry point and startup path: ____________
- Main components and how control flows between them (a diagram helps): ____________
- Important functions (address, recovered name, what it does, how it was determined):

| Address | Name | Purpose | Arguments and result | Evidence |
|-|-|-|-|-|
| | | | | |

## 8. Data structures

| Name | Size | Fields (offset, type, name) | Where used | Revised when |
|-|-|-|-|-|
| | | | | |

Record each revision of a layout and the function that forced it.

## 9. Interaction with the system

Files, registry keys, network endpoints, processes, environment variables, system calls and
library calls that matter: ____________

## 10. Surprises and corrections

What turned out to be different from the first hypothesis, and what made you change your mind:
____________

## 11. Limitations

What was not tested, what the tools could not see, and which findings depend on a single
observation: ____________

## 12. Open questions

1. ____________

## 13. Evidence index

Every saved output, script, capture and database, by file name and hash, in the order a reader
would need them.
```
