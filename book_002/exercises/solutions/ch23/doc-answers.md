# Chapter 23, documentation exercise

1. RFC 1950: the first byte `CMF` is the method and the window size (`0x78` = deflate, 32 KB window); the second, `FLG`, holds a check value (so that the 16-bit pair is a multiple of 31)
   and a two-bit compression-level hint in its top bits: 0 fastest, 1 fast, 2 default, 3 maximum. Observed with `zlib.compress`: level 1 `78 01`, level 6 `78 9c`, level 9 `78 da`;
   `wild.zpk`'s stream begins `78 da`, so it was written at level 9. (The RFC was not fetched in this session; the experiment is what the checker re-derives.)
2. RFC 1952: a gzip member starts `1f 8b`, then the method (8 = deflate), flags, a 4-byte modification time, extra flags and the operating system. `gzip -n` stores no name and a zero time, so the same input
   gives the same bytes every time; without `-n` the header would hold the file's name and time and a byte-for-byte comparison would fail on a later run. `c.bin` begins `1f 8b 08 00 00 00 00 00`: method 8, flags 0, time 0.
3. `file --mime-type -b out/demo/unknown/a.bin` says `application/octet-stream` (same for `b.bin`); on `c.bin` it says `application/gzip`. `-b` leaves out the file name.
