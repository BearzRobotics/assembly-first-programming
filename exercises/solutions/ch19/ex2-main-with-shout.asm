; main.asm - the first file: it USES a function and a variable that are defined in another file.
default rel

extern print_greeting               ; "this name is defined somewhere else; the linker will find it"
extern greeting_count
extern shout
global _start                       ; _start is the program's entry point

section .text
_start:
    call  print_greeting
    call  print_greeting
    call  shout
    mov   edi, [greeting_count]     ; read the other file's variable: 2
    mov   eax, 60
    syscall                         ; exit(greeting_count)
