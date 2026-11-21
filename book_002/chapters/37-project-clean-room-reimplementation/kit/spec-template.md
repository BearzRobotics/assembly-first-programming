# <TOOL> — behavioural specification

Status: what it was derived from (experiments by id), what was NOT used (source, disassembly, decompilation, documentation of the original); who wrote it; the date-free version number.
This document is the **only** thing the implementer receives, together with the test vectors.

## Interface            (options, operands, what is read, what is written, which stream)
## Input                (the grammar of what is accepted, every limit with its exact edge, what is invalid)
## Output               (exact forms, one rule per feature, with the experiment that shows it)
## Errors and status    (every message, the stream it goes to, the exit status, whether processing continues)
## Quirks               (behaviour a compatible implementation needs, even if it looks like a mistake)
## Not tested           (be specific)

Numbered rules F1, F2, ...; each rule cites its experiments (E..). Mark inference.
