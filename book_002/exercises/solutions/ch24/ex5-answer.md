# Chapter 24, exercise 5: the time stamp

`strings -n 5 out/zpkw` shows `ZPK_MTIME`. Run `ZPK_MTIME=1 ./out/zpkw -2 t.zpk out/inputs/tiny.txt` and compare with the
default: the four bytes after the method byte (offsets 26 to 29 in a one-entry archive with the name `tiny.txt`) change from
`00 f1 53 65` (1,700,000,000) to `01 00 00 00` (1). The variable holds a decimal number of seconds; the default is 1,700,000,000.
Version 1 archives do not contain the field at all, so the variable has no effect on them. (Evidence: `check_ch24.py`, exercise 5.)
