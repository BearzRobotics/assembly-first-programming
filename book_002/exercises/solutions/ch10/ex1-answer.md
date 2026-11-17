# Chapter 10, exercise 1 - which clues cover which function

`funcbounds.py`'s four sets, asked about three functions of the stripped curl:

| function | address | clue 1: direct call | clue 2: `endbr64` | clue 3: `lea` | clue 4: pointer in data |
|---|---|---|---|---|---|
| `curl_url_set` | `0x553e0` | **yes** (45 call sites) | yes | no | no |
| `tool_write_cb` | `0x13350` | no | yes | **yes** (`config2setopts+0x24b`) | no |
| `Curl_http_done` | `0x76390` | no | yes | no | **yes** (slot 2 of the HTTP table) |

All three have `endbr64`, because the build uses the distribution's default CET flags: that one clue would have been enough here. The question is which clue each function *needs* if the marker is missing (a build with `-fcf-protection=none`, an embedded toolchain, a hand-written program): `curl_url_set` is found by its callers, `tool_write_cb` only by the `lea` that installs it, and `Curl_http_done` only by the relocation in the protocol table. A function reached by a single route is found by a single clue, and **that is why the clues are combined**. `check_ch10.py` re-derives the table from the stripped program.
