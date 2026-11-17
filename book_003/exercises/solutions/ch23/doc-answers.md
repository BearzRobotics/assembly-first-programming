# Documentation exercise — the `VERSION` command

**Source:** the GNU linker manual, `reference/manuals/gnu/ld.pdf`, section 3.9 "VERSION Command" (page 93 of the manual).

- `local:` — "you can reduce a specified set of symbols to local scope so that they are not globally visible outside of the shared library". In `local: *;` the pattern `*` is a glob that matches every symbol, so after the `global:` list of the node, everything else becomes local.
- `TAB_1.1 { ... } TAB_1.0;` — the manual's example: "`VERS_1.2 { foo2; } VERS_1.1;` ... This node depends upon `VERS_1.1`". The name after the closing brace is the node's **dependency** (its *parent*).

**Verification** with `readelf -V` on the version *definitions* of the library:

```console
$ readelf -V zig-out/v1_1/libtab.so.1.1.0
  000000: Rev: 1  Flags: BASE  Index: 1  Cnt: 1  Name: libtab.so.1
  0x001c: Rev: 1  Flags: none  Index: 2  Cnt: 1  Name: TAB_1.0
  0x0038: Rev: 1  Flags: none  Index: 3  Cnt: 1  Name: TAB_1.1
```

There is **no parent** in this output: `TAB_1.1` has `Cnt: 1`. The library was linked by Zig's linker, lld. The manual describes the GNU linker, so we linked the same object with GNU ld to compare (`ld -shared -soname libtab.so.1 --version-script maps/tab-1.1.map tab11.o`):

```console
  0x001c: Rev: 1  Flags: none  Index: 2  Cnt: 1  Name: TAB_1.0
  0x0038: Rev: 1  Flags: none  Index: 3  Cnt: 2  Name: TAB_1.1
  0x0054: Parent 1: TAB_1.0
```

GNU ld records the dependency as a second name for the node (`Cnt: 2`, `Parent 1: TAB_1.0`); lld accepts the same script and does not record it. The consequence is small: the loader checks the nodes a *program* needs by name (`Version needs`), not the parents of a node, so both libraries work with the same programs. But the two linkers do not produce identical files from the same script, and a tool that reads `Parent` entries will find them only in GNU ld output. (We verified this with GNU ld 2.46 and Zig 0.17.1; `check_ch23.py` repeats both builds.)
