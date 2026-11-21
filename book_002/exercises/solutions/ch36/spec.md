# QTP/1 — protocol specification (reconstructed; Chapter 36 reference solution)

Status: written from recorded sessions and probes of `out/qtpd` and `out/qtpc` (stripped), with the CRC-32 identified in the disassembly of both programs. The source (`samples/qtpd.c`) was not used.
Rules are numbered R1, R2, ...; `check_ch36.py` tests every rule against the real server, and `qtp.py` (client and server) was written from this text alone.
"Observed" means a probe shows it. "Inferred" is marked. Nothing here was tested against any other implementation, and nothing about timing, concurrency or more than one connection at a time.

## Conventions
Text lines end with LF (0x0A) only. Words are separated by one space. Numbers are decimal ASCII. "n bytes" means raw bytes with no encoding. All replies are single lines unless stated.

## Transport and greeting
R1. TCP. One connection is one session; the **server speaks first**. The server in the lab listens on 127.0.0.1; any port. The server handles one connection at a time and keeps no state between connections (queues and message numbers start empty for every connection).
R2. Greeting: `QTP/1 <nonce>\n`, `<nonce>` = 8 lowercase hex digits. Observed sequence: the *k*-th connection since the server started (k = 0, 1, 2, ...) gets `0xC0DE0000 + 0x101 × k`: `c0de0000`, `c0de0101`, `c0de0202`, ... The nonce is a counter, not random (inferred from three observations and checked for twelve; a server that is not freshly started continues its count).

## Authentication
R3. The client's first line must be `AUTH <user> <digest>\n`; `<digest>` is the CRC-32 (the polynomial `0xEDB88320` of zlib/gzip/PNG, initial value and final complement as in RFC 1952) of the ASCII text `<nonce>:<secret>`, written as 8 lowercase hex digits. `<secret>` is the first line of the secret file shared by both sides, without its line end.
Reply `OK welcome <user>\n`. A wrong or malformed AUTH (wrong digest, missing words, upper-case hex) gets `ERR 2 bad digest\n` and the server **closes the connection**. The user name is not part of the digest: any name works with the same secret.
R4. Before a successful AUTH every command except `QUIT` gets `ERR 2 auth required\n` (the connection stays open). `QUIT` always gets `BYE\n` and the server closes.
R15. AUTH may be sent again after success; a success replaces the user name (a session that began as `guest` can become `admin`); a failure closes the connection as in R3.

## Commands (after authentication)
R5. `PUT <queue> <n>\n` followed by exactly `<n>` bytes (no terminator). Reply `OK <id>\n`. `<id>` starts at 1000 for every connection and grows by one for every stored message, across all queues.
R6. A queue name is 1 to 8 characters of `a-z` and `0-9`. Anything else: `ERR 1 bad name\n` (the `<n>` payload bytes are consumed first, so the stream stays in step). A queue exists from its first successful PUT.
R7. `GET <queue>\n`: the oldest message is removed and returned as `MSG <id> <n>\n` followed by `<n>` bytes and one LF. An empty, unknown or badly named queue gives `EMPTY\n`.
R8. `LEN <queue>\n` gives `LEN <count>\n`; unknown or badly named queues count 0.
R9. `PURGE <queue>\n` is for the user name `admin` only: it empties the queue and replies `OK <number removed>\n` (`OK 0` for an unknown queue); any other user gets `ERR 5 forbidden\n`.
R14. The payload is binary-safe: bytes 0x00 and 0x0A inside a message are stored and returned unchanged (GET gives the length in the header; the LF after the payload is a terminator that is not part of the message).

## Limits and errors
R10. A payload is at most 256 bytes. More (or a negative number) gives `ERR 3 too big\n`, which the server sends as soon as it has the header line (it does not wait for the payload), and then closes. (A client that keeps sending after that may lose the reply to a TCP reset: send nothing after a PUT that might be too big until the answer is read.) A queue holds at most 16 messages and at most 8 queues exist; a PUT beyond that gives `ERR 6 queue full\n` (payload consumed, connection stays open).
R11. A line of 160 or more characters without LF: `ERR 1 line too long\n`, then the server closes. 159 characters are accepted (the line is then judged as a command).
R12. A length that is not a number counts as 0 (`PUT jobs abc` stores an empty message and answers `OK <id>`); a number followed by letters counts as the number (`PUT jobs 3x` stores 3 bytes).
R13. Anything else gets `ERR 1 unknown command\n` and the connection stays open: an unknown word, a known word with the wrong number of arguments (`GET` alone, `GET a b`, `PUT a`), an empty line, lower-case commands. Words beyond the third on a line are ignored (`PUT jobs 1 extra` is a PUT).

## Observations about security (not a part of the protocol)
R16. (a) The nonce is predictable (R2); (b) authorisation by the user name that the client chooses (R3, R9); (c) the digest is an unkeyed CRC-32, which is a checksum and not a message authentication code (inferred from the disassembly and the polynomial; the break was not attempted); (d) a recorded AUTH line cannot be replayed on the next connection (its nonce differs): observed, with a real recording.
