# Chapter 2, documentation exercise: Ghidra's own documentation

From `GettingStarted.md` (Ghidra 12.2, in the installation directory) and `support/analyzeHeadlessREADME.html`:

- **(a)** "Java 25 64-bit Runtime and Development Kit (JDK)". The minimum is 25 (`Ghidra/application.properties`: `application.java.min=25`), and it must be a *development kit*, not only a runtime.
- **(b)** `-deleteProject`: delete the project after the run (a throw-away project); `-overwrite`: if the program being imported already exists in the project, replace it.
- **(c)** `-analysisTimeoutPerFile <timeout in seconds>`.

Experiment: importing `hello-secret` twice into the same project directory *without* `-deleteProject`: the first run says `Import succeeded`; the second prints `ERROR REPORT: Found conflicting program file in project: /hello-secret` and `Import failed`. With `-overwrite` the second run prints `WARN REPORT: Removed conflicting program file from project: /hello-secret` and then saves the new copy. `check_ch02.py` runs all three.
