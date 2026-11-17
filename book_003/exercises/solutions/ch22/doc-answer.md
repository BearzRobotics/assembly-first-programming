# Exercise 22.7: "$@" and "$*"

POSIX (Shell Command Language, section 2.5.2 "Special Parameters") says `$@` and `$*` expand to the positional parameters; inside double quotes
`"$@"` becomes **one field per parameter** (and no field at all when there are no parameters), while `"$*"` is **one field** with the parameters joined by the first character of
IFS. Unquoted, both are split like any expansion. Experiment, under dash and zish (`check_ch22.py` runs five cases):

- `set --; for p in "$@"; do echo x; done; echo done` prints only `done`: no parameters, no field.
- `set -- 'a b' c; for p in "$@"; do echo "[$p]"; done` prints `[a b]` and `[c]`.
- the same with `"$*"` prints one line, `[a b c]`; unquoted `$*` splits again into `[a]`, `[b]`, `[c]`.

*The POSIX text was not fetched for this exercise (it is not cached under `reference/manuals/`); the behaviour is verified by experiment against dash.*
