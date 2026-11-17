# Chapter 6, exercise 4 - when does a switch stop being a table?

`python3 ex4-switch-experiment.py` builds seven variants of `classify` with `gcc -O2` and classifies the code:

```text
cases 0..5 (classify)      table lookup of constants
plus case 8                table lookup of constants
plus case 20               table lookup of constants
plus case 50               table lookup of constants   (a table of BYTES: movsx eax,BYTE PTR [rdi+.rodata])
plus case 100              jump table (indirect jmp)   (for 0..5; the case 100 is a separate comparison and sete)
plus case 1000             jump table (indirect jmp)
cases 0,10,20,30,40,50     5 comparisons, no table
```

So the answer depends on what you mean by "stops": a *table of constants* is kept while the values are close together (even with a gap of 40 entries, as a table of bytes);
it is replaced by a *jump table* when a case value is far away (100 and 1000); and by a *compare chain* when the cases are spread out (every tenth value). The compiler's choice is a trade of table size against
the number of comparisons, so there is no single number: this is why you recognize all three shapes (§6.8).
