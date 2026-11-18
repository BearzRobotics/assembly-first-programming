# Chapter 35 — Project 4: Reconstruct an Undocumented Protocol

<!-- diagrams: 2 -->

[Chapter 24](../24-reverse-engineering-network-protocols/README.md) took a protocol apart with help: you knew roughly what you were looking for. This capstone gives you less. Two programs talk to each other over TCP on your own machine. There is no document.
You record them, work out the protocol, write it down, and then prove that the document is right in the only way that counts: by writing a client and a server of your own that the originals accept, and that behave like them.

You need Chapter 24 (framing, probing, differential testing), [Chapter 13](../13-system-and-library-interfaces/README.md) (the recording proxy), [Chapter 23](../23-reverse-engineering-binary-file-formats/README.md)
(a checksum search) and [Chapter 34](../34-project-windows-application/README.md) (the project method: evidence log, numbered claims, rubric). From Book 1: [Chapter 22](../../../book_001/chapters/22-debugging/README.md). Setup: [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md).

By the end of this chapter you can:
- record a conversation without privileges and read message boundaries from it;
- identify an authentication digest from a disassembly and verify the guess against recorded values;
- probe a server for its limits and its errors, with the probes arranged so that the answers can be trusted;
- write a protocol specification in numbered, testable rules, and test it by building an independent client and an independent server, then comparing them with the originals byte for byte.

## 35.1 The brief

> *Client request.* We run `qtpd`, a queue service, and its command-line client `qtpc`. The author is gone and there is no documentation. We need to replace the server with one we control, and keep the client working. Give us a specification precise enough to build a compatible server, and a client that works with the old server.

Given: the stripped programs `out/qtpd` and `out/qtpc`, a shared secret file `out/lab/qtp.secret`, and two scripts for the client (`out/lab/session1.txt`, `session2.txt`). The source is `samples/qtpd.c` and `samples/qtpc.c`: the answer key, not to be opened until your specification is done.
Everything is on `127.0.0.1`: ports 18511 (the server) and 18513 (the recording proxy); no other machine is touched. The programs were written for this book and are harmless.

```text
   what you have and what you will build
   ---------------------------------------------------------------------------------
        qtpc  ----------------------------->  qtpd          (the originals, stripped)
          |             recorded by                |
          |      the proxy (capture.sh)            |
          v                                        v
     recordings, probes, disassembly  --->  specification  (numbered rules R1, R2, ...)
                                                 |
                       your client  <--------  built only from the specification  -------->  your server
                       (talks to qtpd)                                          (talks to qtpc)
   success = four cells: original/original, yours/original, original/yours, yours/yours, same transcripts
```

## 35.2 Set up

```sh
cd book_002/chapters/35-project-undocumented-protocol
make               # builds out/qtpd, out/qtpc (stripped), their unstripped keys, and out/lab
```

<!-- run: ls out/lab -->
```text
qtp.secret
session1.txt
session2.txt
```

Three helpers are provided: `capture.sh` (starts a fresh server, puts the recording proxy between it and the client, runs a script, prints both views), `recproxy.py` (the proxy of Chapter 13), and `probe.py`: a hand-driven client that is missing one thing, the function `digest()`,
which you write in exercise 3. tshark cannot capture on the loopback interface without privileges that this machine does not give; the proxy records the same bytes.

## 35.3 Rules of the project

1. **Evidence log and numbered rules** as in Chapter 34: every rule in your specification has a probe or a recording behind it (`templates/spec-template.md`).
2. **Probe with one hypothesis at a time**, and make the probe fail safely: send nothing after a command that may make the server close the connection (the reason is in exercise 4: a close with unread data becomes a TCP reset that can destroy the reply you wanted to read).
3. **Implementation comes from the specification, not from the server.** When your server and the original disagree, the specification was wrong or incomplete: fix the specification first, then the code.
4. **Mark inference.** "The digest is a CRC-32" is an observation once you have verified it; "so the authentication is weak" is an inference, and the report says so.

## 35.4 Milestone zero: the first recording

Start where every protocol investigation starts: with bytes. This runs a fresh server, the original client with `session1.txt`, and records the wire:

<!-- run: ./capture.sh -->
```text
client:
auth: OK welcome guest
put jobs: OK 1000
put jobs: OK 1001
put mail: OK 1002
len jobs: LEN 2
get jobs: #1000 "build the docs"
get jobs: #1001 "run the tests"
get jobs: EMPTY
len mail: LEN 1
quit: BYE
wire:
S>C 15 b'QTP/1 c0de0000\n'
C>S 20 b'AUTH guest edc04de1\n'
S>C 17 b'OK welcome guest\n'
C>S 26 b'PUT jobs 14\nbuild the docs'
S>C 8 b'OK 1000\n'
C>S 25 b'PUT jobs 13\nrun the tests'
S>C 8 b'OK 1001\n'
C>S 16 b'PUT mail 5\nhello'
S>C 8 b'OK 1002\n'
C>S 9 b'LEN jobs\n'
S>C 6 b'LEN 2\n'
C>S 9 b'GET jobs\n'
S>C 27 b'MSG 1000 14\nbuild the docs\n'
C>S 9 b'GET jobs\n'
S>C 26 b'MSG 1001 13\nrun the tests\n'
C>S 9 b'GET jobs\n'
S>C 6 b'EMPTY\n'
C>S 9 b'LEN mail\n'
S>C 6 b'LEN 1\n'
C>S 5 b'QUIT\n'
S>C 4 b'BYE\n'
```

Each line is one burst in one direction (the proxy joins consecutive chunks). The numbers are byte counts. Read them before you read on: what ends a message? What is the 26-byte burst of the second client line made of?
Where does the value that the client sends (`edc04de1`) come from?

## 35.5 Guided exercises

1. **Capture and boundaries (M1).** Run `./capture.sh` for both scripts and for both users (`./capture.sh out/lab/session2.txt admin`). From the recordings alone, write down how one message ends and the next begins, who speaks first, and what a burst is.
2. **The message catalogue (M2).** List every message you can see, in both directions: its fixed words, its fields, what reply it gets. Mark which differences between the guest and admin recordings are about the user.
3. **The digest (M3).** The client sends a value computed from something the server told it. Find what. Compare recordings to see what changes and what does not; find what the client reads (`strace -e trace=openat`); find the arithmetic in the disassembly of `out/qtpc` (look for a constant that you recognise, Chapter 23);
   then write `digest(nonce, secret)` in `probe.py` and make `./out/qtpd` accept it. Say which parts of the recipe you *found* and which you *guessed and verified*.
4. **Probe the server (M4).** Start `out/qtpd 18511 out/lab/qtp.secret` and use `probe.py` to find: what happens before AUTH, after a wrong digest, with an over-long message, a long line, bad names, odd lengths, binary payloads, a second AUTH, a queue that fills, too many queues, unknown commands, and the user that is different from the others.
   Record every probe. One trap is described in rule 2 above; it will bite you once.
5. **Write the specification (M5).** `templates/spec-template.md`; numbered rules; each marked observed or inferred; the exact edge of every limit; every quirk another implementation would need.
6. **A compatible client (M6).** Write a client from your specification (any language; Python is the quickest) with the script language of `qtpc` (`put`, `get`, `len`, `purge`, `raw`). It must produce the same transcripts as `qtpc` against `qtpd` for both scripts and both users.
7. **A compatible server (M7).** Write a server from your specification. The original `qtpc` must work against it, and a **differential test** must agree: send the same probe sessions to the original and to yours (each freshly started) and compare every reply byte for byte. Fix the specification first when they differ.

```text
   milestone                      produces                         tested by
   -------------------------------------------------------------------------------------------
   1 capture, 2 catalogue         a message table                  re-running the capture
   3 digest                       digest(nonce, secret)            the server accepts it
   4 probes                       limits, errors, quirks           a re-runnable probe each
   5 specification                numbered rules                   each rule has a probe
   6 client, 7 server             independent implementations      the four-cell matrix, differential test
```

## 35.6 Independent challenge

**The interoperability report** (`templates/interop-template.md`). The four-cell matrix (original or yours, client or server), the differential test with its count of sessions and its list of differences and decisions, and the list of what you did **not** compare. Then a short security note, clearly marked as inference:
what could be wrong with this authentication, and which of your observations support each point. The reference result is in `book_002/exercises/solutions/ch35/` (`spec.md`, `qtp.py`, `challenge-answer.md`); compare only after your matrix is complete.

## 35.7 The rubric (20 points)

| Points | What earns them |
|---|---|
| 3 | Framing and messages: the boundaries, the catalogue, the replies, derived from recordings, with log rows |
| 3 | The digest: the algorithm *and* the exact text it covers, found from the disassembly and verified on recorded values |
| 4 | Probing: limits with their exact edges, errors with what follows them (close or continue), quirks; probes that do not destroy their own answers |
| 3 | The specification: numbered, testable, observed/inferred marked, a "not tested" section |
| 3 | Independent client and server built from the specification, not from the originals' output alone |
| 2 | Interoperability: the four-cell matrix and a differential test with a count of sessions |
| 2 | Honesty: inferences marked; untested areas (concurrency, timing, long words) named |

## 35.8 What this chapter did not do

- **Real network capture.** No Wireshark and no `tcpdump` on a real interface: the sessions are on loopback, where this machine does not allow capture. The proxy's log is a faithful record of the bytes and their direction, not of timing or segmentation.
  (`mkpcap.py` from Chapter 13 turns a log into a capture file that tshark reads from standard input, if you want to look at it that way.)
- **Concurrency and timing.** The server serves one connection at a time; nothing was measured about slow or half-open clients.
- **Cryptographic analysis.** The security note is inference from observations; no attack was attempted.

## 35.9 Documentation exercise

Find the definition of CRC-32 in the gzip specification, RFC 1952 (cached in this repository under `reference/manuals/rfc/`), and show by experiment that the recorded digest of exercise 3 is that function applied to the text you found.
Solution: `doc-answer.md`.

## 35.10 Summary and what to carry forward

- A recording tells you the words; probing tells you the grammar; the disassembly tells you the arithmetic; only a second implementation tells you that you understood all three.
- A specification is a set of testable rules. If you cannot write the test, you have an opinion.
- Differential testing finds the places where your picture of the original is wrong, including the places you did not know to ask about. Arrange probes so that the original's behaviour (such as closing the connection) does not destroy the evidence.
- Quirks are part of compatibility: the counter nonce, the length that reads as zero, the user name taken on trust.

Next: [Chapter 36](../36-project-clean-room-reimplementation/README.md) adds the discipline of the clean room: the person who observes is not the person who writes the code.
