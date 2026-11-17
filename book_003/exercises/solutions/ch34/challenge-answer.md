# Independent challenge: RELRO

`challenge.patch` makes the loader honour `PT_GNU_RELRO`: after the relocations are applied and the segments have their final
protections, the pages of the RELRO region are made read-only. The parser remembers the region (it is a program header like the others,
and it was in the list of headers that were merely tolerated); `child` calls `mprotect(..., PROT_READ)` on it after `protect_segments`.

The guest `relro_pie` writes into a constant table. Under the reference loader it succeeds ("wrote into data that RELRO should have made
read-only"); under the patched loader it is killed with SIGSEGV, which the loader reports as the guest's own signal. The acceptance
test still passes (RELRO is not part of the specification, and no accepted program is affected by it: the writable segment of
`pie_rel_pie` is all RELRO, and that program only reads it after relocation).

```values
reference_output = wrote into data that RELRO should have made read-only
patched_status = 4
patched_signal = SIGSEGV
accepted = yes
```
