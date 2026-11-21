# Chapter 18, exercise 4: who compiled `Hot.step`?

`./jit.sh`: by default `Hot::step` is compiled at tiers 3 and 4 (the C1 compiler with full profiling, then the C2 compiler); with `-Xint` (interpreter only) there is no
compilation line for it at all; with `-XX:TieredStopAtLevel=1` only tier 1 (C1 without profiling). The program prints the same number in every mode
(294343786); only the speed differs. Consequence for analysis: a tracer or debugger attached to the JVM sees machine code that was generated in memory a few
milliseconds earlier and has no file on disk; the stable artifact is the class file.
