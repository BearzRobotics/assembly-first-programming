# Chapter 31, documentation exercise: `column(1)` against `tabfmt`

Tested with `column from util-linux 2.41.3` (the checker prints the version it finds and skips the comparison if `column` is missing). Command: `column -t -s "$(printf '\t')"`.

| what | the manual (`man 1 column`) | experiment | `tabfmt` |
|---|---|---|---|
| empty lines | "Empty lines are ignored" (`-L, --keep-empty-lines` keeps them) | `a<TAB>b`, an empty line, `ccc<TAB>d` gives two lines | keeps the empty line (R10) |
| with `-L` | the empty line is kept | the kept line is not empty: it is padded with spaces to the table width | prints an empty line |
| invalid multibyte sequence | "encoded with the x<hex> convention" | the byte `\xff` is written as the four characters `\xff` (a backslash is included: the manual's "x<hex>" omits it) | copies the byte unchanged (R12) |
| separator between columns | "`-o, --output-separator`: default is two spaces" | two spaces | two spaces (R15) |
| trailing spaces | not mentioned | `column` keeps the padding after the last cell | removes them (R15) |
| right alignment | `-R columns`: by column number | `-R 1` right-aligns column 1 including its header | `-r`: every numeric column automatically (R16) |

So `column` is a different program with a similar purpose, and a replacement of one by the other would need a deviations log of its own. The manual and the behaviour disagree on one small point (the backslash in the `\x<hex>` convention).
