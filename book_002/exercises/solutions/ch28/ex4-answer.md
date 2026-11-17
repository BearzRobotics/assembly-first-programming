# Chapter 28, exercise 4: evade the checker, then catch it

`ex4-evasion/range_impl.py` carries the signature `f3 0f 1e fa 41 56 53 48 83 ec 38 64` as `base64.b64decode("8w8e+kFWU0iD7Dhk")`. `implcheck.py` prints `clean`: it looks for hex written out
as hex, not for bytes that are *decoded* at run time. The decoded bytes do occur in the subject (`check_ch28.py` verifies it), so the evasion is real.

What catches it: (1) `ex4-detect.py`, a net for base64 and hex string literals that decode to bytes found in the subject; it catches this one and is itself evaded by xor or by splitting the value. (2) The review
question that beats every net: **what is a function's byte signature doing in a program that implements a specification?** Nothing in the specification calls for it. (3) The log: an implementer
has no business with a disassembly of the function, so the question is where the bytes came from.
