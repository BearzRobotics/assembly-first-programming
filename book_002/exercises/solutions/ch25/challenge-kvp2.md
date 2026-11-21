# Chapter 25, independent challenge: what is new in `kvd2`

Recovered with `kvp2_scan.py` and by hand (all in `check_ch25.py`):

- **Version discovery.** The UDP discovery of `kvd2` answers `KVP2 tcp=PORT` (the first one said `KVP1`): the digit is the highest version the server speaks.
- **Version negotiation.** `HELLO` carries the version byte (byte 3 of the payload). `kvd2` accepts 1 and 2 (anything else: ERROR 5 `bad hello`, as before; `kvd` accepts only 1).
  The version the session said decides what it may use.
- **New requests, version 2 sessions only.** Scanning all 256 types with an empty payload: in a version 1 session `kvd2` answers every type like `kvd` (the six known ones, and `unknown request` for the rest);
  in a version 2 session two more types are not "unknown request": **0x06** (answered by a frame of type **0x85**, a new response, with a two-byte payload) and **0x07** (answered
  `bad payload`, ERROR 6, when empty, which is what a request that wants a payload gives).
- **0x06 COUNT**: no payload; answer 0x85 with a u16 big-endian number: the number of keys stored (checked after 0, 2 and 3 SETs, and after a DEL).
- **0x07 APPEND**: payload as for SET (key length, key, text); adds the text to the *end* of the existing value; `NOTFOUND` (0x83) if the key does not exist; `value too long` (ERROR 3) if the result would exceed 64 bytes;
  `OK` otherwise (checked with a GET afterwards: `blue` + `ish` gives `blueish`).
- **Not determined from the outside:** whether other payload shapes of 0x06 are accepted (a non-empty payload is ignored by `kvd2`: found by sending one); whether the session id differs per session (it was `0x1000` in all runs).
