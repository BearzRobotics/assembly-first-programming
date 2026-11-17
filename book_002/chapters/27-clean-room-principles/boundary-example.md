# Project boundary statement: curl's `-r` option

## Subject
curl 8.23.0, the command-line tool, built as described in `book_002/case-study/PINNED.md` (static, HTTP and FILE only, gcc 15.2.0). The tarball's sha256 is recorded there. The subject of the project is **one option**, `-r` / `--range`.

## Behaviour in scope
What `-r ARG URL` makes the tool do, for `http://` and `file://` URLs: the request header it sends (name, value, position), what it writes to standard output for `file://`, its exit status and its messages for good and bad arguments, and what happens when the option is repeated or competes with `-H`.

## Behaviour out of scope
Everything else: other options, other schemes, redirects, resume (`-C`), multi-range responses (`multipart/byteranges`), TLS, proxies, the library API (`CURLOPT_RANGE`), performance. Anything found "on the way" is noted in the analysis room and left alone.

## Sources allowed
The running program as a black box (arguments in, bytes and exit status out); `curl --help`; the public manual page of curl 8.23.0 and RFC 9110 section 14 (range requests); our own captures against a local server.

## Sources forbidden
curl's source code, including anything copied from it into a bug report or a blog; decompilations or disassemblies of curl by anyone, including ours, after the specification has been promoted; any non-public document.

## Roles
Analyst: the person who runs the program, reads disassembly if they wish, and writes the specification. Implementer: a different person (or, for a solo reader, the same person *after* the specification is frozen, who then treats the analysis room as closed, and says so in the log). Reviewer: someone who reads the specification against the transcripts and signs it.

## Output and licence
The specification, test cases and an independent implementation, published with the book under the book's licence; nothing from curl's source or distribution is included.

## Legal review
Not asked: this is a teaching exercise on an open-source program whose licence permits study and reuse. A real project on a program with a restrictive licence or an end-user agreement would ask a lawyer before the work starts (Chapter 31).
