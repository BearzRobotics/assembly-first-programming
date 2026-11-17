# Chapter 3, exercise 5: break the unpacker

With the four bytes `UPX!` changed to `XPU!` (`sed 's/UPX!/XPU!/g'`):

- `upx -t` (test) and `upx -d` (unpack) both say `NotPackedException: not packed by UPX`: the unpacker looks for its own magic number
  and finds none.
- `identify.py` no longer finds the marker, so its verdict drops from `yes (UPX marker found)` to
  `maybe: the bytes look compressed or encrypted`. It still notices two other things, which do not need the marker:
  **no section header table** (`sections: none`) and **entropy 7.9**.
- The packed program still **runs** and prints `hello`: the stub does not check the marker; only the unpacker, `upx`, reads it (I ran this copy:
  it is our own harmless sample).

To hide a packed file from the tool you would have to defeat *all three* signs: keep a (fake) section header table, and pad or
mix the compressed blob with low-entropy bytes so the average entropy drops below the tool's threshold of 7.2. Real packers
do exactly that, which is why this tool's verdict says "maybe" and not "no": a low entropy proves nothing about the *absence* of a packer.
