# Chapter 35, exercise 4 — probe the server (milestone M4)

With `probe_solution.py` (or your `probe.py` after exercise 3) against `out/qtpd 18511 out/lab/qtp.secret`, each hypothesis one probe; the results are rules R3-R15 of `spec.md` (each tested by `check_ch35.py`):
bad digest closes (R3); commands before AUTH are refused and the connection stays open (R4); 256-byte payloads fit and 257 are refused before the payload is read, with a close (R10); a queue holds 16 messages, there are at most 8 queues (R10);
names are 1-8 characters of `a-z0-9` and the payload is consumed even for a bad name (R6); a line of 160 characters without LF is refused and closes, 159 is accepted (R11); non-numeric lengths count as 0 (R12); wrong arity, lower case, empty lines are `ERR 1 unknown command` (R13);
payloads may contain LF and NUL (R14); a second AUTH changes the user (R15). One trap: after a reply that makes the server close, anything the client sends can turn the close into a TCP reset that destroys the reply; probe such cases with nothing sent afterwards.
