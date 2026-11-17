# tabfmt: behavioural specification, version 2

Status: version 2. Version 1 (`tabfmt-spec-v1.md`) was the first draft; this version adds what differential testing found
(Chapter 30). Every rule has an identifier, so a test case, a deviation entry and an implementation record can point at it.
"Byte" means an octet: tabfmt never decodes text.

## Invocation

- **R1** `tabfmt [-s C] [-w N] [-r] [-H] [FILE]`. Options follow the conventions of GNU `getopt(3)`: `-w5` and `-w 5` are the
  same, `-rH` is `-r -H`, an option may come after FILE, and `--` ends the options. The option letters are `s` and `w` (each
  takes an argument), `r` and `H`. An option argument is whatever follows, even if it starts with `-`. The `POSIXLY_CORRECT`
  environment variable is not specified.
- **R2** Input is FILE, or standard input when FILE is absent or is `-`. More than one FILE is a usage error.
- **R3** Exit status: 0 success; 1 FILE could not be opened; 2 usage error; 3 a line is too long.
- **R4** Messages go to standard error, exactly (`NAME` is FILE as given, `N` a decimal number, `X` one option letter):
  `tabfmt: separator must be one character`, `tabfmt: bad width`, `tabfmt: option -X needs an argument`,
  `tabfmt: unknown option -X`, `tabfmt: too many arguments`, `tabfmt: NAME: REASON` (REASON is the C library's `strerror` text,
  for example `No such file or directory`), `tabfmt: line N is too long`. Options are processed from left to right and the
  first error ends the program, before FILE is opened.
- **R5** FILE that exists but is a directory is read as empty input (no output, status 0).

## Input

- **R6** The input is split at the byte `\n`. A last line without `\n` still counts. A final `\n` does not create an extra empty
  line. Empty input produces no output.
- **R7** A line whose length, counted in bytes before the `\n`, is 4096 or more is an error: status 3, message `line N is too long`
  (N counts from 1), and nothing is written to standard output, even for the lines before it. The check is made before R8 and R9.
- **R8** One trailing `\r` is removed from the line (after R7).
- **R9** A NUL byte ends the line: the bytes from the first NUL to the end of the line are ignored (after R8).
- **R10** A line that is empty after R8 and R9 is blank. A blank line is printed as an empty line. It takes no part in widths, the numeric
  test or the number of columns.

## Fields and widths

- **R11** A line is split at every occurrence of the separator byte (default TAB, `-s C` sets it; C must be exactly one byte). A line
  with k separators has k+1 fields; fields may be empty. A row with fewer fields than the table has columns has empty cells on the right.
- **R12** The width of a field is its length in bytes. A UTF-8 character that is two bytes long counts 2.
- **R13** `-w N`: when N > 0 a field longer than N bytes is cut to its first N-1 bytes followed by `~` (N = 1 gives `~`); the cut field
  is what is measured and printed. N = 0 means no limit. A negative N is a usage error. A value that is not a plain integer is read like
  C `atoi`: leading spaces and an optional sign are skipped, digits are read, anything after them is ignored, no digits means 0.
  (Numbers above 2147483647 are not specified.)
- **R14** The width of a column is the largest width over the non-blank rows, after R13.

## Output

- **R15** Each non-blank row is printed as its cells (missing cells included) separated by two spaces; a cell is padded with spaces on the
  right to the width of its column; spaces at the end of the line are removed. Every line ends with `\n`.
- **R16** `-r` : a column is numeric when it has at least one non-empty cell outside the header (see R17) and every non-empty cell outside the
  header consists of an optional `-` followed by one or more digits `0-9` (decided on the cell before R13 cuts it). Numeric columns are padded on the
  left instead: right-aligned, header cell included. Empty and missing cells do not make a column non-numeric.
- **R17** `-H` : the first line of input (whatever it contains, even a blank line) is the header: R16 ignores it. After printing it, a rule is
  printed: for every column of the table, as many `-` as the column is wide, columns separated by two spaces.
