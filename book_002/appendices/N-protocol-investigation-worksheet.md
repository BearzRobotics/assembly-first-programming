# Appendix N — Protocol Investigation Worksheet

A worksheet for working out an undocumented network protocol from recorded traffic: the setting and what your capture method cannot see, the framing rule, the layout of each message, the message types, the state machine of a conversation, and how far an independent client or server interoperates with the original. [Chapter 24](../chapters/24-reverse-engineering-network-protocols/README.md) works through an example. The first thing to write down is the *method's limits* (section 1): a recording proxy sees the application's bytes but not its timing; a capture of encrypted traffic shows nothing about the messages.

The template below is also kept as a plain file, [templates/protocol-investigation-worksheet.md](../templates/protocol-investigation-worksheet.md), to copy into your own project; the two are identical (the test compares them). Fill the blanks (`____`) and delete rows you do not need; do not delete a section, write "none" instead, so that a reader can tell a section that was considered from one that was forgotten.

<!-- listing: ../../../templates/protocol-investigation-worksheet.md -->
```text
# Protocol investigation worksheet

Case: ____________   Analyst: ____________   Started: ____-__-__   Last updated: ____-__-__
Goal (what the finished description will let someone do): ______________________________________

Mark every claim: **O** observed in a capture or trace, **I** inferred from several
observations, **A** assumed.

## 1. Setting

- Client and server programs (name, version, hash): ____________
- Transport (TCP, UDP, a Unix socket, a serial line, a pipe): ____________   Port or path:
  ____________
- Where the traffic was recorded and by what (proxy, `strace`, `tcpdump`, a debugger):
  ____________
- What this method cannot see (encrypted traffic, loopback, timing): ____________
- Is the traffic encrypted? How was that decided? ____________

## 2. Captures

| Id | File | What the program was asked to do | Messages | SHA-256 |
|-|-|-|-|-|
| C1 |  |  |  |  |

Keep one capture per scenario, and write the scenario down before running it.

## 3. Framing: where does a message start and end?

- Delimiter, fixed length, length prefix, or one message per datagram: ____________
- Length field: where, how wide, what byte order, what it counts (payload only, or header too):
  ____________
- How a reader resynchronizes after garbage: ____________
- Maximum message size, and what happens above it: ____________

## 4. Message layout

| Offset | Size | Field | Type | Values seen | Meaning | Status | Evidence |
|-|-|-|-|-|-|-|-|
| | | | | | | | |

Checksums or authentication codes: which bytes, which algorithm, how verified: ____________
Sequence numbers or identifiers: where they are, how they advance, what happens on a gap:
____________

## 5. Message types

| Type | Name (yours) | Direction (C-S, S-C) | Purpose | Example (hex) | Reply expected |
|-|-|-|-|-|-|
| | | | | | |

Unused type values you tried and how the peer reacted: ____________

## 6. Conversation (state machine)

| State | Event or message received | Action | Next state |
|-|-|-|-|
| | | | |

- How a session starts (hello, version negotiation, login): ____________
- How it ends (close message, timeout, connection drop): ____________
- Behavior on a bad message (error reply, silent drop, disconnect): ____________
- Timers (keep-alives, retransmission): ____________

## 7. Versions and capabilities

What a peer announces about itself, and which messages appear only in a later version:
____________

## 8. Test client or server

- Written from this worksheet only (not from the original code): [ ] yes
- Interoperates with the original: client against the original server [ ] server against the
  original client [ ]
- Interoperability matrix (rows: your implementation, the original; columns: scenarios from
  section 2): ____________
- Differences still visible on the wire (header bytes, ordering, timing): ____________

## 9. Open questions

1. ____________

## 10. Evidence index

Every capture, script and output, by file name.
```
