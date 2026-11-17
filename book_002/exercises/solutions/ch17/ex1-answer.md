# Chapter 17, exercise 1: the rule inside `Tally.class`

From `javap -c -p -cp out Tally` (no source needed):

* `weight(int)`: `iload_0; ifge 11; iconst_2; iload_0; ineg; imul; goto 12; iload_0; ireturn`. A negative number is replaced by twice its absolute value, a
  non-negative one is returned unchanged.
* `label(int)`: divides by 100 (`bipush 100; idiv`) and a `lookupswitch` maps 0 to "small", 1 to "medium" and everything else to "large".
* `main`: for each argument, `Integer.parseInt`, `weight`, adds to the static field `total`; if `total` is above 1000 (the constant `CAP`) it stores 1000 and leaves the
  loop; then prints `total`, a space and `label(total)`.

Predictions and results (`java -cp out Tally ...`): `5 -7 20` prints `39 small` (5 + 14 + 20); `150` prints `150 medium`; `600 450` prints `1000 large` (the cap, then
the loop stops); `-300` prints `600 large`. The same facts come from Ghidra: `ghidra.sh out/Tally.class decompile weight_int_int` shows
`if (param1 < 0) { param1 = param1 * -2; } return param1;`.
