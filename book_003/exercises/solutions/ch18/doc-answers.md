# Documentation exercise — Table 7-1

In the cached Intel SDM (PDF pages 3352 and 3353) the vectors with *Error Code: Yes* are **8** (#DF double fault, always zero), **10** (#TS), **11** (#NP),
**12** (#SS), **13** (#GP), **14** (#PF), **17** (#AC) and **21** (#CP). `pushesErrorCode` in `kernel/isr.zig` also lists **29** and **30**: they
are AMD's #VC (VMM communication exception) and #SX (security exception), documented in the AMD64 Architecture Programmer's
Manual Volume 2 (which is not among the cached manuals: AMD's PDF could not be fetched by script, see `reference/manuals/MANIFEST.md`),
and Intel's table lists vectors 22-31 as reserved. Listing them is harmless on Intel processors, which never raise them.
`check_ch18.py` extracts both pages and compares.
