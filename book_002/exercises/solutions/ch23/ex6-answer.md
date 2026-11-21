# Chapter 23, exercise 6 — prove the line endings

`ex6_lineendings.py` runs `wcount-clang` (Linux) and `wcount-clang.exe` (under Wine) on `samples/sample.txt` with and without `-b`, and checks that:

- the Linux output contains no `\r` (and ends in `\n`);
- the Windows output without `-b` has `\r\n` at the end of the line (the C runtime's text mode);
- the Windows output with `-b` has no `\r`, and the Linux output and the `-b` Windows output are **byte-identical apart from the platform name** (`linux` against `windows`).

On the real Windows 11 machine (`windows/lineend.txt`, build 10.0.22631.6199) the report is 61 bytes without `-b`, ending `0d 0a`, and 60 bytes with `-b`, ending `0a`: Windows does what Wine does.
