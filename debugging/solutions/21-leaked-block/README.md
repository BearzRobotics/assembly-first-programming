# Solution — 21-leaked-block  (SPOILER)

**Symptom:** none that you can see. The output is right and the exit status is 0. The program loses memory only while it runs, and only for empty lines, so this bug passes every test that looks at the output.

**Diagnosis:** compare what the program took from the kernel with what it gave back. The allocator (Chapter 14) makes one `mmap` per block and one `munmap` per block, so the counts must be equal when the program ends:

```console
$ printf 'hi\n\nyo\n\n\n' | strace -e trace=mmap,munmap ./echo 2>&1 >/dev/null | awk '/mmap\(/{m++} /munmap\(/{u++} END{print "mmap",m,"munmap",u}'
mmap 5 munmap 2
```

Five lines were read and five blocks taken, but only two were returned. The three that were not are the three empty lines. `tests/check_leaks.py` of the final OSE program does this comparison for every session, block by block (by address).

**Root cause:** the block is allocated *before* the program decides what to do with the line. The normal path ends with `mem_free`; the early path for an empty line jumps to the next iteration without it. Every exit from the region where a block is owned has to give it back: with two exits there are two places to free (or, better, one place that both exits reach).

**Fix:** free the block on the empty-line path too (`solutions/21-leaked-block/echo.asm`), or test for the empty line *before* allocating, so that the early path owns nothing. The second is usually better: it leaves less to remember.

**Lesson:** a leak is an *accounting* bug, so look for it with accounting: count what was taken and what was returned, outside the program. Read a function with the question "at each `ret` or `jmp` out of here, what do I still own?"
