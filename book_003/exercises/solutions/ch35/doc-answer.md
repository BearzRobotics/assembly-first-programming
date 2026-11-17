# Documentation exercise: the page-fault error code

The Intel Software Developer's Manual, Volume 3A, section 5.7 (Page-Fault Exceptions) and Figure 5-12 (cached in
`reference/manuals/vendor/intel-sdm.pdf`; PDF page 3297 of the cached edition, printed page 5-37): bit 0 (P) is 0 when "there is no
translation for the linear address because the P flag was 0 in one of the paging-structure entries"; bit 1 (W/R) is 1 when the
access causing the fault was a write and 0 when it was a read; bit 2 (U/S) tells user from supervisor mode.

Experiment (`doc.patch`): read the unmapped page first (`_ = probe.*`), then write it.  The first access is the one that faults.
With a read the kernel prints `err=0x00000000`; with the original write it prints `err=0x00000002`.  Both have bit 0 clear.

```values
read_err = 0x00000000
write_err = 0x00000002
sdm_page_has_wr_bit = yes
```
