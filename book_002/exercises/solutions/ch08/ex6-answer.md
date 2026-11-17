# Chapter 8, exercise 6: `curl -V`

`./gdbb.sh gdb/s7-hypotheses.gdb out/curl-stripped -V | grep -E 'already hit|^[0-9]+ '` shows all three breakpoints hit once, exactly as for `--version`: `-V` is the short form of the same option, handled by the same function (the version printer at `0x11e5b0`), and the output is the same four lines.
