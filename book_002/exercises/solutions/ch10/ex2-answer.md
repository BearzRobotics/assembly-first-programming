# Chapter 10, exercise 2 - the longest name

```console
$ echo "abcdefghijklmnopqrstuvwxyzabcd 5 ff" | ./out/recfilter
OK ABCDEFGHIJKLMNO 16 ...
```

Only **15** characters survive, upper-cased. In `handle_line` the call to `copy_name` is preceded by `mov edx,0x10`: the third argument is 16. Inside `copy_name` the loop bound is `lea r10d,[rdx-0x1]` (n - 1 = 15) and the loop ends with `cmp rdx,r10; jne`, after which `mov BYTE PTR [rdi+r9*1],0x0` writes the terminating zero. The destination is the 16-byte `name` field at the start of the struct (the next field, `qty`, is at offset 0x10), so 15 characters and a zero fill it exactly. A 16th character would overwrite `qty`; the program is safe because the loop stops at 15. `check_ch10.py` runs the 30-character name and compares the output with the model.
