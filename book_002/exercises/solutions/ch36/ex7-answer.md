# Chapter 36, exercise 7 — an independent server (milestone M7)

`qtp.py server PORT SECRETFILE` is a Python server written from `spec.md` (it reproduces the counter nonce, the limits, the quirks). Two tests: (1) the original client `qtpc` talks to it and prints the same transcripts as against `qtpd` (claim R18, the cells C client x Python server);
(2) **differential testing**: 27 probe sessions (12 probe lists as guest and as admin, plus the three unauthenticated and bad-digest ones) are sent to both servers, each freshly started, and every reply, greetings included, must be byte for byte equal (claim R17).
The first attempt failed on probes that continued sending after a closing error (the real server's reply was lost to a TCP reset): the probes were changed, not the servers, because the reset is the kernel's behaviour (see exercise 4's trap).
