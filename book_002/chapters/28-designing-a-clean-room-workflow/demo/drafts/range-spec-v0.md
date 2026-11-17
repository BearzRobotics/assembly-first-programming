# curl -r (the range option): behaviour, version 0 (HTTP requests only)

Subject: curl 8.23.0, the command-line tool. Scope: what `-r ARG URL` makes the tool send for an `http://` URL, and how it fails on a bad argument.
Evidence: transcript T1 (nine runs of the tool against a recording server).

| id | rule |
|---|---|
| R1 | With `-r ARG`, the request carries one header line `Range: bytes=VALUE` (observed in all eight accepted cases). |
| R2 | VALUE is ARG unchanged, with one exception (R3). Examples: `0-9` gives `bytes=0-9`; `-7` gives `bytes=-7`; `0-4,10-14` gives `bytes=0-4,10-14`. |
| R3 | If ARG consists only of decimal digits, VALUE is ARG followed by a minus sign: `5` gives `bytes=5-`. |
| R4 | There is no validation: `abc`, `9-0` and `1-2-3` are sent exactly as typed (`bytes=abc`, `bytes=9-0`, `bytes=1-2-3`) and the exit status is 0. |
| R5 | If ARG is empty, no request is made. Standard error gets two lines: `curl: option -r: blank argument where content is expected` and `curl: try 'curl --help' for more information`; the exit status is 2. |

Not covered (version 0): `file://` URLs, repeated `-r`, `-r` together with `-H`, other methods, multi-range responses. Assumed, not observed: nothing.
