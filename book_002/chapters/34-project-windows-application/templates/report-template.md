# Technical report: <program>

Analyst, date of the build you examined, tool versions (Ghidra, Wine, compiler of your own samples).

## 1. Summary            (five sentences a stranger can act on)
## 2. Scope, method, what was NOT done   (static / dynamic; every place where "ran" means "ran under Wine")
## 3. Identification     (format, architecture, subsystem, stripped or not, how it was built)
## 4. Dependencies       (libraries, the imports that predict the behaviour, what is absent)
## 5. Architecture       (the program's own functions with addresses and sizes; the call structure)
## 6. Inputs             (files, environment, registry, command line: each one tested)
## 7. Commands and outputs   (a table: invocation, output, exit status)
## 8. File formats and data rules
## 9. Interfaces         (plug-ins, exports, structures: how each was proved)
## 10. Behaviour that is not documented   (what you found, how you know, what you only infer)
## 11. Windows API use   (the calls the program itself makes, counted)
## 12. Exit codes and errors
## 13. Limits            (what you did not test, and why)

Number every finding (C1, C2, ...) and cite the evidence log row(s) for it.
