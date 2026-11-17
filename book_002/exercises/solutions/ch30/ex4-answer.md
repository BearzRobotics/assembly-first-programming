# Chapter 30, exercise 4: a decision, written down

Observed (the original, input `abcdefgh<TAB>x`):

| `-w` value | result | why |
|---|---|---|
| `2147483647` | no cut | the largest `int` |
| `2147483648` | `tabfmt: bad width`, status 2 | `atoi` converts the long `strtol` result to `int`: 2147483648 becomes -2147483648, which is negative |
| `4294967296` | no cut | 2^32 becomes 0 as an `int`, which means "no limit" |
| `4294967297` | `~  x` (a cut to width 1) | 2^32 + 1 becomes 1 |
| `99999999999` | no cut | 99999999999 mod 2^32 is 1215752191, a width larger than the field |

These are accidents of integer conversion, not a design. Replicating them would copy a bug (a width of 4294967297 meaning 1) and would need a
paragraph of rules nobody wants.

**Entry for `deviations.md`:**

> ## D6: `-w` above 2147483647 (deviation)
> - **Reference:** converts the value with `atoi` into a 32-bit `int`: 2147483648 is a usage error, 4294967296 means "no limit", 4294967297 means 1 (R13 says: not specified).
> - **Evidence:** the table above (`ex4-answer.md`).
> - **Decision:** deviate: any value above 2147483647 is `tabfmt: bad width`, status 2. **Reason:** the behaviour is an integer-conversion accident. **Risk:** a script that passed a width of 2^32 to mean "no limit" fails; I know of none.
> - **Test:** three cases in `deviations.json` under a new tag, e.g. `wbig` with expected status 2 and `tabfmt: bad width`; the generator would need to produce such widths, and `difftest.py` would report that tag as a known deviation.

`deviations.json` needs: a new entry `D6` with `"rule": "R13"`, a `"tag"` the generator can set, `"cases"` (new case ids in `cases/cases.py`) and the `"expect"` (rc 2, empty stdout, `tabfmt: bad width\n`).
One line of `tabfmt.py` implements it: in `parse_width`, `if n > 2147483647: die("bad width", 2)`; `check_ch30.py` applies that change to a copy.
