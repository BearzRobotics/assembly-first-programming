# Exercise 1: asking the loader to explain

    rload --explain zig-out/bin/hello
    rload --explain zig-out/bin/pie_rel_pie
    rload --explain /bin/true

* `hello` is an executable at fixed addresses (ET_EXEC): two loadable segments, entry `0x4011dc`, no relocations. The first segment
  (`0x400000..0x4001dc`, read-only) holds the ELF header and the program headers; the second is the code (`r-x`). There is no
  writable segment: the program has no data.
* `pie_rel_pie` is position-independent (ET_DYN): its addresses start at 0, the loader places it at `0x10000000`, and three
  `R_X86_64_RELATIVE` relocations (the three pointers of its string table) are applied before it runs. It has three loadable
  segments: read-only, `r-x`, and a writable one (the relocated table is in it).
* `/bin/true` is refused with `E_INTERP`: it is dynamically linked (it names a dynamic linker), and this loader has no dynamic linker.

```values
hello_type = fixed addresses (ET_EXEC)
hello_segments = 2
hello_entry = 0x4011dc
pie_type = position independent (ET_DYN)
pie_segments = 3
pie_relocations = 3
true_refusal = E_INTERP
```
