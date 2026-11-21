# Appendix P — Behavioral Specification Template

A skeleton for a behavioral specification: a description of what a program does, written so that someone who has never seen the program or its code can implement the same behavior. Chapter 30 explains how to write one and Chapter 31 how to build from it. The two ideas to hold on to are in the header of the template: every statement cites an observation or a public source, and every requirement is marked **Verified**, **Observed** or **Assumed**, so that the implementer knows which parts to trust.

The template below is also kept as a plain file, [templates/behavioral-specification-template.md](../templates/behavioral-specification-template.md), to copy into your own project; the two are identical (the test compares them). Fill the blanks (`____`) and delete rows you do not need; do not delete a section, write "none" instead, so that a reader can tell a section that was considered from one that was forgotten.

<!-- listing: ../../../templates/behavioral-specification-template.md -->
```text
# Behavioral specification: ____________

Version: ____   Date: ____-__-__   Author: ____________   Status: draft / reviewed / frozen

This document describes what the program does, as observed from outside. It describes behavior,
not implementation: it says what happens, never how the original code is organized. Every
statement cites an observation or a public source (the identifier in brackets, for example
[O-12]).

Each requirement is marked: **Verified** (observed repeatedly, with a test), **Observed** (seen
once or in one configuration), or **Assumed** (reasonable, but not tested). Words: **must** is a
verified requirement of compatibility; **may** is allowed variation; **unspecified** means the
original's behavior was not determined.

## 1. Scope

- What is described: ____________
- What is not described: ____________
- The program observed (name, version, platform, hash): ____________

## 2. Terms

| Term | Meaning in this document |
|-|-|
| | |

## 3. Invocation and environment

- Command line: arguments, options, their order and defaults: ____________
- Environment variables that change behavior: ____________
- Files it reads or writes without being told (configuration, logs): ____________
- Exit status: 0 means ____________; each non-zero value means ____________

## 4. Inputs

For each kind of input (standard input, a file, a network message, an argument): its format, its
limits, what is accepted and what is rejected.

| Id | Input | Valid form | Limits | Source |
|-|-|-|-|-|
| | | | | |

## 5. Outputs

For each output (standard output, standard error, files, network messages): exact format,
ordering, whitespace, encoding, and what varies from run to run (time, process ids, ordering of
unordered items).

| Id | Output | Format | Varies? | Source |
|-|-|-|-|-|
| | | | | |

## 6. Behavior

Numbered requirements in the order a user meets them. Each states the condition, the result, and
the status.

| Id | When | Then | Status | Source |
|-|-|-|-|-|
| B1 |  |  |  |  |

## 7. File formats and protocols

Where a file or a message is part of the behavior, refer to a separate format description or
protocol description and state which version: ____________

## 8. Edge cases

| Id | Case (empty, maximum, repeated, out of order) | Behavior | Status | Source |
|-|-|-|-|-|
| | | | | |

## 9. Errors

| Id | Cause | Message text (exact) | Output stream | Exit status | Status | Source |
|-|-|-|-|-|-|-|
| | | | | | | |

## 10. Side effects

Files created or changed, network connections opened, processes started, signals sent or
handled, the state left behind: ____________

## 11. Compatibility notes

Quirks that a compatible implementation must reproduce even though they look like mistakes, and
quirks that it need not: ____________

## 12. Test cases

Derived from the observations; each can be run against the original and against the new
implementation.

| Id | Setup | Command or input | Expected result (exact) | Requirement | Observation |
|-|-|-|-|-|-|
| T1 |  |  |  |  |  |

## 13. Unknowns

What was not determined, so that no one assumes it was: ____________

## 14. Change log

| Version | Date | Change | Reason |
|-|-|-|-|
| | | | |
```
