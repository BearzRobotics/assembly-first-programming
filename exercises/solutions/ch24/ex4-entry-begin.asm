# Chapter 24, exercise 4: a one-file program whose entry point is called `begin`, not `_start`.
# Build:  llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g ex4-entry-begin.asm -o ex4.o && ld -e begin -o ex4 ex4.o
# Check:  readelf -h ex4 | grep Entry     and     nm ex4 | grep begin     print the same address.
# Without `-e begin`, ld warns "cannot find entry symbol _start; defaulting to ..." and starts at the
# beginning of .text, which here happens to be `begin` too, so be sure to test the -e form.
.intel_syntax noprefix

.globl begin
.text
begin:
    mov   eax, 60                   # exit(3)
    mov   edi, 3
    syscall
