# tabfmt: behavioural specification, version 1 (first draft)

Written from a first round of experiments with the reference program (a few dozen runs on small text files). Rules are numbered V1-n.

- **V1-1** `tabfmt [-s C] [-w N] [-r] [-H] [FILE]`; each option is a separate word. Without FILE it reads standard input.
- **V1-2** The input is text, one line per row. Lines are separated by newlines.
- **V1-3** A row is split into fields at the separator character (default TAB; `-s C` changes it). Fields may be empty.
- **V1-4** The width of a column is the length of its longest field, in characters. Cells are padded with spaces on the right and separated
  by two spaces. Spaces at the end of a line are removed. Rows with fewer fields than the table has columns are treated as having empty cells.
- **V1-5** An empty line is copied through as an empty line and does not affect the widths.
- **V1-6** `-w N` cuts fields longer than N characters to N-1 characters followed by `~`. `-w 0` means no limit.
- **V1-7** `-r` right-aligns the columns in which all cells (outside the header) are whole numbers, optionally negative.
- **V1-8** `-H` treats the first line as a header and prints a rule of `-` characters under it, one group per column, separated by two spaces.
- **V1-9** Errors go to standard error. A missing file: `tabfmt: NAME: No such file or directory`, status 1. Wrong usage (unknown option,
  an option without its argument, a separator that is not one character): status 2. A line longer than 4096 characters:
  `tabfmt: line N is too long` and status 3.
