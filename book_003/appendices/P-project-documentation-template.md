# Appendix P — Project Documentation Template

The template every project of Part VII ends with, and a model for documenting any systems component. A component that cannot be used from its documentation has not been finished: the interface, the ownership of memory and resources, the failure behaviour and the compatibility promises are exactly what a caller cannot guess from the code. The same text is kept as a plain file, [templates/project-documentation.md](../templates/project-documentation.md), which you copy into your project; the test checks that the two are identical. Related material: [Appendix O](O-systems-programming-testing-checklist.md) (what the tests must cover, to be described in section 8), [Appendix G](G-c-abi-and-interoperability-reference.md) (section 6), and the documentation chapter of this book ([Chapter 30](../chapters/30-documentation-and-maintenance/README.md)). Book 2's report and specification templates ([Appendix Q](../../book_002/appendices/Q-reverse-engineering-report-template.md), [Appendix P](../../book_002/appendices/P-behavioral-specification-template.md)) are the investigator's counterparts.

<!-- diagrams: 0 -->

## P.1 How to use it

Fill every section; write "not applicable" rather than deleting one (a missing section looks like a forgotten one). Keep the commands in the build section *tested*: if you can, make them a `make test`-checked block of your project's README the way the chapters of this book do. Section 11 is the most valuable and the most often skipped.

## P.2 The template

<!-- listing: ../../../templates/project-documentation.md -->
```text
# PROJECT NAME

One sentence: what it is and who it is for.

## 1. Status

Version, date, and one line of honesty: what works, what is experimental, what is missing.

## 2. Build and run

Exact commands, copy-pasteable, for a clean machine. Pinned versions (Zig, C compiler, QEMU, other tools). Anything that needs root or special hardware, stated first.

## 3. Interface

For a library: the public API (every exported function, its arguments, results, errors). For a utility: usage line, options, exit statuses, standard input and output behaviour. For a service: configuration, sockets, signals handled, files written. For a boot program: the boot interface it uses and the output device.

## 4. Memory and resource ownership

Who allocates, who frees, with which allocator. Descriptors, processes, mappings: who closes, kills, unmaps. What happens on failure half-way.

## 5. Errors and failure behaviour

The error set. What the caller must handle. What the component does when its input is malformed, its resources run out, or its peer disappears.

## 6. ABI and compatibility

Layout of exported structures (offsets and sizes), calling convention, byte order, the version number and what changes it, what a newer or older peer sees. Platforms and targets covered and not covered.

## 7. Design

The pieces and how they fit (one diagram). The decisions that were not obvious, each with the alternative that was rejected and why. Invariants the code relies on.

## 8. Tests

What the tests check, how to run them, the control that must fail, the independent check, the seeds. What they do not cover.

## 9. Security

Trust boundaries, what is validated, what privileges are needed, known risks.

## 10. Packaging and release

Files installed, versions, changelog, how to report a bug.

## 11. Not run, not verified

An explicit list of what was not tested (platforms, hardware, loads) and claims taken from documentation without an experiment.
```
