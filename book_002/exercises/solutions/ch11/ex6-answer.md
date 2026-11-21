# Chapter 11, exercise 6 - the other way round

```console
$ python3 sigmatch.py out/static_b_key out/static_a out/static_a_key
reference: 1332 functions with symbols, 907 distinct signatures of 6+ instructions
target:    1079 function candidates found without symbols
matched:   882 candidates carry a reference signature (179 of them could be more than one reference function)
scored against the target's own symbols: 882 of 882 matches have the right name
           the reference also has 1017 of the 1079 candidates by name; 882 of those were matched
```

**The same 882 matches** (and the same 179 ambiguous ones, and 882 of 882 right). That is the expected result: the matches are the library functions that *both* programs contain, and a function that both contain is in the intersection whichever you call the reference. What differs is the part that is not in the intersection: the target now has 1,079 candidates (not 1,083), because `static_a` pulls in a slightly different set of library functions than `static_b`, and its reference of 1,332 functions has 907 distinct long-enough signatures. The lesson: **the choice of reference changes what you can *name*, not how many of the shared functions you recognize**. A reference with more of the library in it finds more. `check_ch11.py` runs the swapped pair.
