# Independent challenge (Chapter 28): a small command shell as a UEFI application.
#   help        list the commands            time        print the date and time (RuntimeServices->GetTime)
#   mem         usable memory, in MiB        mod N       the OSE modifier of the score N (3 to 18)
#   off         power off (ResetSystem)      anything else: "Unknown command."
# The line editor is the one from modifier.asm: echo, Backspace, Enter (CR).
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main

.data
t_banner: .asciz "OSE shell. Type help.\n"
t_prompt: .asciz "> "
t_help:   .asciz "commands: help time mem mod N off\n"
t_unk:    .asciz "Unknown command.\n"
t_badmod: .asciz "Score must be 3 to 18.\n"
t_mod:    .asciz "Modifier: "
t_minus:  .asciz "-1\n"
t_zero:   .asciz "0\n"
t_plus:   .asciz "+1\n"
t_mem:    .asciz " MiB usable\n"
t_dash:   .asciz "-"
t_sp:     .asciz " "
t_colon:  .asciz ":"
t_nl:     .asciz "\n"
t_erase:  .asciz "\b \b"
c_help:   .asciz "help"
c_time:   .asciz "time"
c_mem:    .asciz "mem"
c_mod:    .asciz "mod "
c_off:    .asciz "off"

.section .bss,"bw"
.balign 16
line:     .zero 80
mapbuf:   .zero 16384
msize:    .zero 8
mkey:     .zero 8
dsize:    .zero 8
dver:     .zero 8
timebuf:  .zero 16

.text
# read_line() -> eax = length; the line (ASCII, ended with 0) is in `line`. At most 60 characters; only printable ASCII is kept.
read_line:
    push  rbx
    sub   rsp, 48                   # entry 8, one push, then a multiple of 16
    xor   ebx, ebx
.Lrl_key:
    call  wait_key
    test  eax, eax
    jnz   .Lrl_char
    cmp   edx, 8                    # scan code 8: the terminal's Backspace
    je    .Lrl_back
    jmp   .Lrl_key
.Lrl_char:
    cmp   eax, 13
    je    .Lrl_enter
    cmp   eax, 8
    je    .Lrl_back
    cmp   eax, 32
    jb    .Lrl_key
    cmp   eax, 126
    ja    .Lrl_key
    cmp   ebx, 60
    jae   .Lrl_key
    lea   rcx, [rip + line]
    mov   [rcx + rbx], al
    inc   ebx
    mov   ecx, eax
    call  put_char
    jmp   .Lrl_key
.Lrl_back:
    test  ebx, ebx
    jz    .Lrl_key
    dec   ebx
    lea   rcx, [rip + t_erase]
    call  puta
    jmp   .Lrl_key
.Lrl_enter:
    lea   rcx, [rip + line]
    mov   byte ptr [rcx + rbx], 0
    lea   rcx, [rip + t_nl]
    call  puta
    mov   eax, ebx
    add   rsp, 48
    pop   rbx
    ret

# str_eq(rcx = a, rdx = b) -> eax = 1 if the two zero-terminated strings are equal
str_eq:
.Lse_next:
    mov   al, [rcx]
    cmp   al, [rdx]
    jne   .Lse_no
    test  al, al
    jz    .Lse_yes
    inc   rcx
    inc   rdx
    jmp   .Lse_next
.Lse_yes:
    mov   eax, 1
    ret
.Lse_no:
    xor   eax, eax
    ret

# after_prefix(rcx = text, rdx = prefix) -> rax = the address just after the prefix if text starts with it, else 0
after_prefix:
.Lap_next:
    mov   al, [rdx]
    test  al, al
    jz    .Lap_yes
    cmp   al, [rcx]
    jne   .Lap_no
    inc   rcx
    inc   rdx
    jmp   .Lap_next
.Lap_yes:
    mov   rax, rcx
    ret
.Lap_no:
    xor   eax, eax
    ret

# do_time(): print "2026-11-16 23:59:01"
do_time:
    sub   rsp, 40
    lea   rcx, [rip + timebuf]
    xor   edx, edx
    mov   rax, [rip + rt]
    call  [rax + RT_GET_TIME]
    lea   rax, [rip + timebuf]
    movzx ecx, word ptr [rax]
    call  put_dec
    lea   rcx, [rip + t_dash]
    call  puta
    lea   rax, [rip + timebuf]
    movzx ecx, byte ptr [rax + 2]
    call  put_dec2
    lea   rcx, [rip + t_dash]
    call  puta
    lea   rax, [rip + timebuf]
    movzx ecx, byte ptr [rax + 3]
    call  put_dec2
    lea   rcx, [rip + t_sp]
    call  puta
    lea   rax, [rip + timebuf]
    movzx ecx, byte ptr [rax + 4]
    call  put_dec2
    lea   rcx, [rip + t_colon]
    call  puta
    lea   rax, [rip + timebuf]
    movzx ecx, byte ptr [rax + 5]
    call  put_dec2
    lea   rcx, [rip + t_colon]
    call  puta
    lea   rax, [rip + timebuf]
    movzx ecx, byte ptr [rax + 6]
    call  put_dec2
    lea   rcx, [rip + t_nl]
    call  puta
    add   rsp, 40
    ret

# do_mem(): the Conventional pages of the memory map, in MiB
do_mem:
    push  rsi
    push  r12
    push  rdi
    sub   rsp, 48                   # entry 8, three pushes: 0 mod 16 after them? 8 + 24 = 32: yes; then 48 keeps it
    mov   qword ptr [rip + msize], 16384
    lea   rcx, [rip + msize]
    lea   rdx, [rip + mapbuf]
    lea   r8, [rip + mkey]
    lea   r9, [rip + dsize]
    lea   rax, [rip + dver]
    mov   [rsp + 32], rax
    mov   rax, [rip + bs]
    call  [rax + BS_GET_MEMORY_MAP]
    xor   edi, edi
    test  rax, rax
    jnz   .Ldm_print
    mov   rax, [rip + msize]
    xor   edx, edx
    div   qword ptr [rip + dsize]
    mov   r12, rax
    lea   rsi, [rip + mapbuf]
.Ldm_scan:
    test  r12, r12
    jz    .Ldm_print
    cmp   dword ptr [rsi], 7
    jne   .Ldm_next
    add   rdi, [rsi + 24]
.Ldm_next:
    add   rsi, [rip + dsize]
    dec   r12
    jmp   .Ldm_scan
.Ldm_print:
    mov   rcx, rdi
    shr   rcx, 8
    call  put_dec
    lea   rcx, [rip + t_mem]
    call  puta
    add   rsp, 48
    pop   rdi
    pop   r12
    pop   rsi
    ret

# do_mod(rcx = the text after "mod "): a one- or two-digit score, nothing else
do_mod:
    push  rbx
    sub   rsp, 48
    xor   ebx, ebx
    xor   edx, edx                  # digits
.Ldm2_digit:
    movzx eax, byte ptr [rcx]
    test  eax, eax
    jz    .Ldm2_end
    sub   eax, '0'
    cmp   eax, 9
    ja    .Ldm2_bad
    cmp   edx, 2
    jae   .Ldm2_bad
    imul  ebx, ebx, 10
    add   ebx, eax
    inc   edx
    inc   rcx
    jmp   .Ldm2_digit
.Ldm2_end:
    test  edx, edx
    jz    .Ldm2_bad
    cmp   ebx, 3
    jl    .Ldm2_bad
    cmp   ebx, 18
    jg    .Ldm2_bad
    lea   rcx, [rip + t_mod]
    call  puta
    lea   rcx, [rip + t_minus]
    cmp   ebx, 8
    jle   .Ldm2_show
    lea   rcx, [rip + t_zero]
    cmp   ebx, 12
    jle   .Ldm2_show
    lea   rcx, [rip + t_plus]
.Ldm2_show:
    call  puta
    jmp   .Ldm2_out
.Ldm2_bad:
    lea   rcx, [rip + t_badmod]
    call  puta
.Ldm2_out:
    add   rsp, 48
    pop   rbx
    ret

efi_main:
    sub   rsp, 40
    call  uefi_init
    lea   rcx, [rip + t_banner]
    call  puta
.Lmain_loop:
    lea   rcx, [rip + t_prompt]
    call  puta
    call  read_line
    test  eax, eax
    jz    .Lmain_loop               # an empty line: ask again
    lea   rcx, [rip + line]
    lea   rdx, [rip + c_help]
    call  str_eq
    test  eax, eax
    jz    .L1
    lea   rcx, [rip + t_help]
    call  puta
    jmp   .Lmain_loop
.L1:
    lea   rcx, [rip + line]
    lea   rdx, [rip + c_time]
    call  str_eq
    test  eax, eax
    jz    .L2
    call  do_time
    jmp   .Lmain_loop
.L2:
    lea   rcx, [rip + line]
    lea   rdx, [rip + c_mem]
    call  str_eq
    test  eax, eax
    jz    .L3
    call  do_mem
    jmp   .Lmain_loop
.L3:
    lea   rcx, [rip + line]
    lea   rdx, [rip + c_mod]
    call  after_prefix
    test  rax, rax
    jz    .L4
    mov   rcx, rax
    call  do_mod
    jmp   .Lmain_loop
.L4:
    lea   rcx, [rip + line]
    lea   rdx, [rip + c_off]
    call  str_eq
    test  eax, eax
    jz    .L5
    call  power_off
    jmp   .Lmain_loop
.L5:
    lea   rcx, [rip + t_unk]
    call  puta
    jmp   .Lmain_loop
