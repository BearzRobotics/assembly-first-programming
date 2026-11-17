# Exercise 22.2: quoting and expansion

Run under `dash -c` and `zish -c` in a directory with `a.txt b.txt list.txt` (and a hidden file), `check_ch22.py` compares the
two. The rules, one case each (output after `=>`):

| script | output |
|---|---|
| `x='a  b'; echo $x` | `a b` (unquoted: field splitting, the two blanks become one separator) |
| `x='a  b'; echo "$x"` | `a  b` (quoted: one field, spaces kept) |
| `echo '$HOME' "$HOME" $HOME \| tr -d '/' \| wc -w \| tr -d ' '` | `3` (single quotes keep `$HOME` literal; the other two expand) |
| `echo "a  b"'c d'e` | `a  bc de` (adjacent quoted pieces join into one word) |
| `echo a\ b` | `a b` (a backslash quotes one character) |
| `echo *.txt` | `a.txt b.txt list.txt` (pathname expansion, sorted) |
| `echo "*.txt"` | `*.txt` (quoted: no globbing) |
| `x='*.txt'; echo $x` | `a.txt b.txt list.txt` (a glob in an unquoted expansion result IS expanded) |
| `x='*.txt'; echo "$x"` | `*.txt` |
| `echo $(echo a   b)` | `a b` (the substitution's output is split) |
| `echo "$(echo a   b)"` | `a   b` |
| `echo $((2+3*4)) ${nope:-d}` | `14 d` |

The scripts in the first column are exactly the strings `check_ch22.py` runs.

```
x='a  b'; echo $x
x='a  b'; echo "$x"
echo '$HOME' "$HOME" $HOME | tr -d '/' | wc -w | tr -d ' '
echo "a  b"'c d'e
echo a\ b
echo *.txt
echo "*.txt"
x='*.txt'; echo $x
x='*.txt'; echo "$x"
echo $(echo a   b)
echo "$(echo a   b)"
echo $((2+3*4)) ${nope:-d}
```
