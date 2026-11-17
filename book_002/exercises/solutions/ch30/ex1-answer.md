# Chapter 30, exercise 1: kill the mutants

`python3 mutants.py --conform --harder` shows three survivors of the 55 cases. `ex1-cases.py` has the three cases that kill them:

| case | rule | mutant it kills | what it pins |
|---|---|---|---|
| `two-trailing-cr` | R8 | all trailing CRs removed | only ONE trailing `\r` is removed: `a\tb\r\r\n` leaves a `\r` in the last cell |
| `lone-minus` | R16 | a lone `-` is a number | a `-` with no digit after it is text, so the column is not right-aligned |
| `trailing-ws` | R15 | any whitespace trimmed at the end | only spaces are removed from the end of a line; a TAB at the end of a cell (with `-s ,`) stays |

Run: `python3 conform.py --extra ../../exercises/solutions/ch30/ex1-cases.py` (58 cases, 0 failed for the real implementation) and
`python3 mutants.py --conform --harder --extra ../../exercises/solutions/ch30/ex1-cases.py` (3 mutants, 0 survived).

**Why a case belongs in the suite even though the implementation already passes it.** A passing test proves nothing about the test: the suite
is there to fail when someone *changes* the program. A case that no fault can make fail is decoration. The mutants are the proof that these
three cases can fail; the expected results were recorded from the original, so each pins a behaviour of the original, not an opinion.
