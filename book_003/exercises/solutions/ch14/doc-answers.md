# Documentation exercise: PIPE_BUF

`man 7 pipe`: "POSIX.1 says that write(2)s of less than PIPE_BUF bytes must be atomic: the output data is written to the
pipe as a contiguous sequence. Writes of more than PIPE_BUF bytes may be nonatomic: the kernel may interleave the data with
data written by other processes. POSIX.1 requires PIPE_BUF to be at least 512 bytes. (On Linux, PIPE_BUF is 4096 bytes.)"
`doc_atomic.zig`: two children each write 2000 records of exactly 4096 bytes (all `A` or all `B`) into one pipe; the parent
reads 4000 records, **0 mixed**. The converse (a 4097-byte write *may* interleave) is not demonstrated: the standard says
"may", so a test that did not see interleaving would prove nothing, and one that did would depend on timing.
