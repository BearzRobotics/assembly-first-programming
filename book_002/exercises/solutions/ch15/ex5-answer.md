# Chapter 15, exercise 5: without sections

`elfparse.py out/elfdemo_nosections dynamic` gives the same `NEEDED libgreet.so`, `NEEDED libc.so.6` and `RUNPATH $ORIGIN` as for `out/elfdemo_stripped`, and `elfparse.py ... relocs` lists the same 13 records. `readelf -rW` on the section-less file says "There are no static relocations in this file", because it looks for *sections*; with `--use-dynamic` it finds the same 13 through the dynamic section. The two files differ in 14 bytes at most (`e_shoff` and three 16-bit fields): the checker counts them. `readelf -S` says "There are no sections in this file."

The lesson: **everything the loader uses is reachable from the program headers**. The section table adds names and convenience for tools.
