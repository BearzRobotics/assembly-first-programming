# Behavioural specification: the `-r` / `--range` option of the curl command-line tool

**Version 1.** Subject: curl 8.23.0, the command-line tool, in the build pinned by `book_002/case-study/PINNED.md` (static, only `http` and `file`). Every case ran
as `curl -s -S [ARGS...] URL`. Evidence is in `cases/curl-range.jsonl` (64 cases, recorded by running the tool); the rules are also an executable model, `range_model.py`.
Terms: **ARG** is the text after `-r`; **N** a decimal number written with ASCII digits `0-9`; **size** the length in bytes of the file in a `file://` URL.

## Status of a rule

| status | meaning |
|---|---|
| OBSERVED | seen in the cases listed in the last column; an implementation must reproduce it |
| DOCUMENTED | stated in the tool's own `--help` text or an RFC; also observed where cases are listed |
| INCIDENTAL | seen, but a program that differs is not wrong: it is not a promise (still tested, reported as a note) |
| ASSUMED | believed, never tested: **no implementation may rely on it, and no test depends on it** |
| UNSPECIFIED | behaviour exists and was seen on a few inputs; the specification does not define it |

## Part A: the request, for `http://` URLs

| id | status | rule | cases |
|---|---|---|---|
| R1 | OBSERVED | With `-r ARG`, the request carries exactly one header line `Range: bytes=VALUE`, whatever the method (R8). | C01 C02 C03 C04 |
| R2 | OBSERVED | VALUE is ARG unchanged, unless R3 applies. Nothing is validated: `abc`, `9-0`, `1-2-3`, ` 5`, `+5`, `-` and `0-4, 6-8` are sent as typed (R4). | C01 C02 C03 C04 |
| R3 | OBSERVED | If ARG begins with a number N (at most 9223372036854775807) that is **not** followed by a minus sign, VALUE is N followed by `-`; N is written without leading zeros. `5` gives `5-`, `007` gives `7-`, `0` gives `0-`. | C05 C06 C07 C26 C40 C56 |
| R4 | OBSERVED | Any other ARG is sent unchanged and the exit status is 0: no check that the range is well formed, ordered or numeric. | C08 C09 C10 C11 C12 C28 C29 C60 |
| R5 | OBSERVED | If ARG is empty, no request is made. Standard error gets `curl: option NAME: blank argument where content is expected`, where NAME is the option **as typed** (`-r` or `--range`), and `curl: try 'curl --help' for more information`; the exit status is 2. Any empty ARG does this, even when a later `-r` is valid. | C13 C14 C55 C64 |
| R6 | OBSERVED | If `-r` is given more than once, only the last is used. (Also on `file://`.) | C14 C15 C53 |
| R7 | OBSERVED | `--range ARG` is the same option as `-r ARG`. (Documented: `-r, --range <range>`.) | C16 C64 |
| R8 | OBSERVED | The header is sent for other methods as well: `-X POST` and `-I` (HEAD) carry it too. | C17 C18 |
| R9 | OBSERVED | A user-supplied header `-H 'Range: ...'` replaces the generated one: the request has exactly one `Range:` line, the user's text unchanged, whichever order `-r` and `-H` came in. With `-H` alone it is the only one. | C19 C20 C21 |
| R10 | INCIDENTAL | Position: the generated header follows the `Host:` line; a user-supplied one comes last. | C22 C23 |
| R11 | ASSUMED | The name in `-H` is matched case-insensitively (`range:`). Not tested. | |
| R21 | INCIDENTAL | R3 also applies when N is followed by anything that is not a minus sign (`5abc`, `12 34`, `1.5-3` give `5-`, `12-`, `1-`): the rest of ARG is dropped. | C24 C25 C57 C58 C59 |
| R22 | OBSERVED | A number above 9223372036854775807 is not rewritten: R3 does not apply and ARG is sent as typed. | C26 C27 |
| R24 | OBSERVED | Without `-r` (and without a user `Range:` header) no `Range:` line is sent. | C62 |

## Part B: the output, for `file://` URLs

The file below has size `size` and holds the bytes `0123456789abcdefghij...` (the cases use size 20 and, once, 0). VALUE is the text of R2/R3 (so `12` is `12-`); the rules read VALUE.

| id | status | rule | cases |
|---|---|---|---|
| R12 | OBSERVED | `A-B` with A at most B: standard output is bytes A to B inclusive; an end past the file is cut to the last byte; A equal to size gives empty output and status 0; A above size is status 36, standard error `curl: (36) failed to resume file:// transfer`, empty output. | C30 C31 C32 C33 C34 C35 C36 |
| R13 | OBSERVED | `A-`: the bytes from A to the end. A equal to size is empty with status 0; A above size is status 36 as in R12. | C37 C38 C39 C40 |
| R14 | OBSERVED | `-S` with S at least 1: the last S bytes. S equal to size plus one is the whole file (not an error); S above size plus one is status 36 with `curl: (36) Could not resume download`. | C41 C42 C43 C44 |
| R15 | OBSERVED | A malformed range gives empty output, status 33 and `curl: (33) Requested range was not delivered by the server`: `A-B` with B below A, `-0`, text without a leading number or minus (`abc`), a plus sign (`+3-5`). | C45 C46 C47 C48 |
| R16 | OBSERVED | Of a comma-separated list (`0-1,4-5`) only the first range is used. | C49 |
| R17 | INCIDENTAL | Text after a complete range is ignored (`2-5x` gives bytes 2 to 5); a number followed by something that is not a minus sign counts as `A-` (R21). | C50 C51 |
| R19 | OBSERVED | An empty file with `-r 0-5` gives empty output and status 0. | C52 |
| R20 | OBSERVED | A user `-H 'Range: ...'` has no effect on a `file://` request: the output is that of `-r`. | C54 |
| R23 | OBSERVED | A lone `-` is the whole file. | C61 |
| R25 | OBSERVED | Without `-r` the whole file is written. | C63 |

## Not specified

| id | status | what |
|---|---|---|
| R18 | UNSPECIFIED | `file://` ranges whose numbers do not fit in 64 bits: the two inputs tried gave status 33; the specification does not define it. The random tests skip them. |
| R26 | UNSPECIFIED | Anything not listed: other schemes, redirects, resume (`-C`), multi-range responses, interaction with `-o`, the library option `CURLOPT_RANGE`. |

## How this was tested

`python3 speccheck.py` runs the 64 cases against the real tool; `--model` runs them against `range_model.py`; `--random N` compares the real tool and the model on N random command lines inside the specified domain (numbers around the file size, the four forms `A-B`, `A-`, `-S`, `A`, lists, bad text, repeated options, `-H`).
