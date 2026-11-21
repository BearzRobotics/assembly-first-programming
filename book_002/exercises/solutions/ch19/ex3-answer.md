# Chapter 19, exercise 3: one byte of difference

Change `symdemo: checksum` to `symdemo: checksUm` in a copy of the source, build it with the Makefile's two commands (clang `-g -gcodeview -c`, then `lld-link /debug /brepro`), and compare:

- the new executable has a **different GUID**, so a different symbol-server key (`symdemo.pdb/<GUID><age>/symdemo.pdb`);
- `python3 -I guidmatch.py NEW.exe OLD.pdb` prints `MISMATCH` and exits with status 1; `guidmatch.py NEW.exe NEW.pdb` says `match`;
- building the *unchanged* source twice gives the *same* record (that is what `/brepro` is for).

So the GUID is a fingerprint of the link, and a debugger will not load a PDB of another build. `check_ch19.py` does the whole experiment in a temporary directory.
