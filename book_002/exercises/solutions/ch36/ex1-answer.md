# Chapter 36, exercise 1 — capture a session and find the message boundaries (milestone M1)

`./capture.sh` (chapter directory) records session 1: `S>C` 15 bytes `QTP/1 c0de0000\n`, `C>S` 20 bytes `AUTH guest edc04de1\n`, and so on. What the recording shows:
- TCP carries a byte stream; the proxy joins consecutive chunks in one direction, so a recorded "message" is a *burst*, not necessarily one protocol message. The 26-byte burst `PUT jobs 14\nbuild the docs` is **two** things: a header line (`PUT jobs 14\n`, 12 bytes) and 14 payload bytes (12 + 14 = 26).
- Boundaries: a command or reply is a text line ending in LF (0x0A); `PUT` and `MSG` are followed by a payload whose length is the number in the header (14 and 14); after a `MSG` payload there is one more LF.
- The server speaks first; the client's first line is an `AUTH`; the two sides alternate strictly (every client line gets one reply line), except `PUT` and `GET` which carry a payload.
This is the reading of the log; the rules are numbered R1-R7 in `spec.md` and tested by `check_ch36.py`. Not done: a pcap read by tshark (it cannot capture on loopback here; `mkpcap.py` rebuilds a capture from the log).
