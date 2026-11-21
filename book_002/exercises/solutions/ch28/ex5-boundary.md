# Project boundary statement: a clean-room ZPK writer

## Subject
The ZPK archive writer `zpkw` of Book 2, Chapter 24, built from `samples/zpkw.c` with gcc 15.2.0 and stripped (the binary `out/zpkw`); sha256 as recorded
by `provlog.py` when it is first observed. Subject of the project: the **writer's observable behaviour** (command line, archive bytes, messages, exit status).

## Behaviour in scope
`zpkw [-2] OUT FILE...`: the archive written (header, entries, run-length choice, checksums, the time stamp and `ZPK_MTIME`), the usage line and exit status 2, the
message and exit status for an unreadable input, and the file-name rule (the last path component).

## Behaviour out of scope
Reading ZPK archives (a separate program), version numbers other than 1 and 2, the C library's behaviour, speed and memory use, and the inputs larger than 4 GiB.

## Sources allowed
The running writer as a black box; the format table and observations of Chapter 24 sections 24.2 to 24.8 (not section 24.9); RFC 1952 section 8 for CRC-32.

## Sources forbidden
`samples/zpkw.c` and `out/zpkw_key` (the answer key built from it); any disassembly or decompilation of `zpkw`; the Chapter 24 parser `zpk.py` as a *source of code*
(it is an independent implementation made from the table, but its author knew the answer).

## Roles
I have read `samples/zpkw.c` (Chapter 24, section 24.9), so I **cannot** be the implementer. Analyst: me, writing the specification from the table and new
experiments. Implementer: a person who has not done Chapter 24's section 24.9 (a colleague, or the reader of Chapter 31 who stops reading at section 24.8). Reviewer:
a third person, or the implementer reading the specification critically before writing any code and recording their questions.

## Output and licence
The specification and test cases (public, same licence as this repository) and the implementer's code (their own).

## Legal review
Not needed for a program we wrote for teaching; for a real program, ask first (Chapter 32). A clean-room procedure does not by itself make a project lawful.
