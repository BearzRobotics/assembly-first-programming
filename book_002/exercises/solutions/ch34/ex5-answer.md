# Chapter 34, exercise 5 — the plug-in interface and the row layout (milestone M5)

The plug-ins' exports: `python3 pe.py exports out/report_text.dll` -> `Render` (ordinal 1), `Version` (ordinal 2). The decompilation of `main` calls `GetProcAddress(hModule, "Render")` and calls the result with four arguments
(rows, count, buffer, capacity): `Render(const Row *rows, int n, char *out, int cap)`. The row layout is proved by an experiment, not guessed: `probe_plugin.c` is a plug-in of our own that reports the distance between two
rows (24) and the integers at offsets 16 and 20 of the first row (qty and price). `plugin=probe.dll` is enough to use it. Claim C14. A DLL that is found but has no `Render` stops the program with `plugin has no Render` (exit 4): C10.
