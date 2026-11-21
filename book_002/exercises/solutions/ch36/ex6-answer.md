# Chapter 36, exercise 6 — an independent client (milestone M6)

`qtp.py client PORT USER SECRETFILE SCRIPT` in this directory is a Python client written from `spec.md`, with the same script language as the original `qtpc`. Tested against the original server `qtpd`: the transcripts of `session1.txt` and `session2.txt`
(as guest and as admin) are identical to those of `qtpc` (`check_ch36.py`, claim R18: the matrix cell Python client x C server equals C client x C server). It connects, reads the greeting, answers with `AUTH` and the CRC-32 digest, and reads each reply by its framing:
a line for most, a line and then `n + 1` bytes for `MSG`.
