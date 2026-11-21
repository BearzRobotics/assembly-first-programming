# Chapter 21, exercise 4: search order

`out/solo/apisurvey.exe` has no DLL beside it. Run from `out/decoy` it loads the decoy `plug2.dll` from the *current directory* (loader trace: `plug2.dll  native  ../decoy`) and `plug2_twice(21)` returns 63. Run from `out/solo` it fails (`LoadLibrary("plug2.dll") failed`). The only difference is the current directory. The original program in `out/` finds `plug2.dll` in its own directory first and returns 42. The Windows guest gives the same (`transcripts/windows-search.txt`).
