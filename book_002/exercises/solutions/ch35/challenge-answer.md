# Chapter 35, independent challenge — the interoperability report

The reference deliverable is `spec.md` plus the interoperability matrix tested by `check_ch35.py`:

| | C server (`qtpd`) | Python server (`qtp.py`) |
|---|---|---|
| C client (`qtpc`) | reference behaviour | the same four transcripts |
| Python client (`qtp.py`) | the same four transcripts | the same four transcripts |

(four transcripts = scripts 1 and 2, each as guest and as admin), the differential result (27 sessions, 0 differences), and the list of deviations: **none known** for the probed behaviour. What was not compared: timing, concurrent connections, behaviour when the client sends data
after a closing error (kernel dependent), words longer than 15 characters (the C server's token buffer truncates them; the spec does not describe this and `qtp.py` does not emulate it), user names of 32 or more characters.
