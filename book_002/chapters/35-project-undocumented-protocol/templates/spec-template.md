# <PROTOCOL> — specification (reconstructed)

Status: what it was written from (recordings, probes, disassembly), tool versions; what was NOT used (source code, documentation of the product).
Rules are numbered R1, R2, ...; every rule must be tested by a probe you can re-run. Mark each statement *observed* or *inferred*.

## Conventions        (line ends, number format, byte order, string encoding)
## Transport          (who connects, who speaks first, how many sessions at a time, what state lives where)
## Framing            (how one message ends and the next begins: delimiter, length prefix, fixed size)
## Session setup      (greeting, authentication: what is computed, from what, in which order)
## Messages           (one subsection per message: fields, ranges, reply)
## State              (what the server remembers, for how long, what resets)
## Limits and errors  (every limit with its exact edge; every error text and what happens next: closes or continues)
## Quirks             (behaviour that a compatible implementation needs but nobody would design)
## Observations about security (not part of the protocol)
## Not tested
