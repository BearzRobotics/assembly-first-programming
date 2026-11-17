# Chapter 35, exercise 5 — write the specification (milestone M5)

The result is `spec.md` in this directory: 16 numbered rules (R1-R16), each stating observed behaviour, with the inferred and untested parts marked. It follows `templates/spec-template.md` (transport, framing, messages, state, errors, limits, quirks, security observations, what was not tested).
A good spec states the *boundary rules* (LF lines, length-prefixed payload, one more LF after MSG), the *digest recipe* with the text it covers, every limit with its exact edge (159 / 160, 256 / 257, 16, 8) and every quirk that a compatible server needs (non-numeric length is 0, counter nonce).
Test of the spec: `qtp.py` (exercises 6 and 7) was written from `spec.md` only and passes the interoperability matrix: `check_ch35.py`, claims R17 and R18.
