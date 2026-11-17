# Chapter 36, exercise 2 — the analyst's experiments (milestone M2)

The analyst runs the original on chosen inputs, one hypothesis at a time (`kit/try.sh`), and logs every run: 45 experiments E01-E45 in `provenance.tsv`, reproducible with `evidence.py`. They are grouped by the question they answer:
the input grammar (E02-E07), the output forms (E08), rounding (E09-E12, E39, E40), signs and zero (E13-E16), width (E17-E19, E37, E45), separators (E20, E21), the option errors and the stream they use (E22-E31, E43), exit status (E32, E33), and the two surprises:
the 255-character pieces (E34-E36: a long line is two lines) and the 190-digit edge (E41, E42: digits after the 190th are dropped). Neither is in any help text; both would break a "compatible" tool that merely formats numbers correctly. Method that found them: for every limit one input on each side of the edge.
