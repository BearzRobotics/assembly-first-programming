# Configuration

`tally --config FILE` reads one setting per line, `key = value`. `#` starts a comment and blank lines are ignored.

| Key | Values | Default | Effect |
|---|---|---|---|
| `mode` | `all`, `lines`, `words`, `bytes` | `all` | which counters are printed when `-l`, `-w`, `-c` are not given |
| `max_line_warn` | a whole number | `0` | warn on standard error when a line is longer than this many bytes; `0` is off |

An unknown key, a line without `=` and a value that does not fit are errors; the message gives the file name and the line number and
the exit status is 2. A key that a later version adds is therefore an error for an older `tally`: that is on purpose (a misspelled
key must not be silently ignored) and it is why [adding a key is a minor release](compat.md#what-each-kind-of-change-needs).

Example:

```text
# warn about long lines, show only words
mode = words
max_line_warn = 100
```
