# Chapter 36, exercise 6 — compatibility and differential testing (milestone M6)

`compat-report.md`: 45 vectors, 240000 random lines under 12 option sets, 400 random argument lists, 0 differences; the generator and its limits are stated; the list of what was not compared is explicit. The tester compares standard output, **complete standard error**, and exit status; the argument-list test found nothing,
but it is what would have caught a wrong message text. A differential test is only as good as its generator: the edges (limits at 30, 190, 199, 255) were put into the generator because the experiments had found them. `check_ch36.py` reproduces the numbers.
