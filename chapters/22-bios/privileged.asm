# privileged.asm: the instructions that make a boot sector work, tried from an ordinary Linux program.
# Assemble with  --defsym WHICH=1 (hlt), 2 (in), or 3 (int 0x10). Each one kills the program: the processor in user mode
# (ring 3) is not allowed to halt, to read an I/O port, or to call an interrupt that belongs to the kernel and BIOS.
.intel_syntax noprefix
.globl _start
.text
_start:
.if WHICH == 1
    hlt                             # stop the processor until an interrupt: a privileged instruction
.elseif WHICH == 2
    in    al, 0x60                  # read the keyboard controller's port: privileged for ordinary programs
.else
    int   0x10                      # on a PC with a BIOS, this prints; here the vector belongs to the kernel
.endif
    mov   eax, 60                   # exit(0), if we are still alive (we are not)
    xor   edi, edi
    syscall
