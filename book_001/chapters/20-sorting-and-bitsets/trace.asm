# trace.asm - run quicksort or the merge sort on the numbers of ONE input line and print what happens at every step, as raw
# lines that render_trace.py turns into the diagrams of Chapter 20. The library's sort routines contain a SORT_TRACE hook,
# which is empty in every ordinary build; this program defines it. Command: q N... (quicksort)   m N... (merge sort of indexes)
#   in: the numbers          E1 lo hi i j : array     (after the median of three; the pivot is parked at hi-1)
#   E2 lo hi i j : array     (i and j stopped on the wrong sides; about to swap)    E3 ...  (the pivot is placed at i)
#   M width : indexes        (after a merge pass; the runs are now `width`*2 long)    out: the result
.intel_syntax noprefix

.globl _start
.include "io.inc"

# ---- the hook ----------------------------------------------------------------------------------------------------------
.macro SORT_TRACE event
    push  rax
    push  rcx
    push  rdx
    push  rsi
    push  rdi
    push  r8
    push  r9
    push  r10
    push  r11
    sub   rsp, 8                    # nine pushes and this keep the stack aligned inside the sort routines
    mov   edi, \event
    call  trace_hook
    add   rsp, 8
    pop   r11
    pop   r10
    pop   r9
    pop   r8
    pop   rdi
    pop   rsi
    pop   rdx
    pop   rcx
    pop   rax
.endm
.equ SORT_TRACE_DEFINED, 1

.include "sort.inc"
.include "numbers.inc"

.data
defstr t_in, "in:"
defstr t_out, "out:"
defstr t_colon, " :"
defstr t_e, "E"
defstr t_m, "M "
defstr t_sp, " "
defstr t_nl, "\n"
defstr t_bad, "bad number\n"

.bss
line:    .skip 8192
idx:     .skip 4 * MAXN
scratch: .skip 4 * MAXN
trace_n: .skip 4

.text

# put_num(edi = n): a space, then the number
put_num:
    push  rbx
    mov   ebx, edi
    say   t_sp
    mov   edi, ebx
    call  write_num
    pop   rbx
    ret

# put_array(rdi = address, esi = how many)
put_array:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    xor   r13d, r13d
.Lput_array_next:
    cmp   r13d, r12d
    jae   .Lput_array_done
    mov   edi, [rbx + r13*4]
    call  put_num
    inc   r13d
    jmp   .Lput_array_next
.Lput_array_done:
    say   t_nl
    pop   r13
    pop   r12
    pop   rbx
    ret

# trace_hook(edi = event, rcx = i, r8 = j); reads the sort routine's callee-saved registers rbx, r12, r13, r14
trace_hook:
    push  rbx
    push  rbp
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8
    mov   ebp, edi                  # the event
    cmp   ebp, 4
    je    .Ltrace_hook_merge
    mov   r14, rcx                  # i
    mov   r15, r8                   # j
    say   t_e                       # events 1-3: the quicksort's array is in rbx, lo in r12, hi in r13
    mov   edi, ebp
    call  write_num
    mov   edi, r12d
    call  put_num
    mov   edi, r13d
    call  put_num
    mov   edi, r14d
    call  put_num
    mov   edi, r15d
    call  put_num
    say   t_colon
    mov   rdi, rbx
    mov   esi, [rip + trace_n]
    call  put_array
    jmp   .Ltrace_hook_out
.Ltrace_hook_merge:                 # event 4: the pass that just finished wrote r12; the run width was r14 (before doubling)
    say   t_m
    mov   edi, r14d
    call  write_num
    say   t_colon
    mov   rdi, r12
    mov   esi, r13d
    call  put_array
.Ltrace_hook_out:
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbp
    pop   rbx
    ret

_start:
    lea   rdi, [rip + line]
    mov   esi, 8192
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    movzx ebx, byte ptr [rip + line]
    lea   rdi, [rip + line + 1]
    lea   rsi, [rax - 1]
    call  parse_numbers
    test  eax, eax
    js    .L_start_bad
    mov   r12d, eax                 # n
    mov   [rip + trace_n], eax
    say   t_in
    lea   rdi, [rip + nums]
    mov   esi, r12d
    call  put_array
    cmp   bl, 'q'
    jne   .L_start_merge
    lea   rdi, [rip + nums]
    mov   esi, r12d
    call  quick_u32
    say   t_out
    lea   rdi, [rip + nums]
    mov   esi, r12d
    call  put_array
    jmp   .L_start_exit
.L_start_merge:
    lea   rdi, [rip + idx]
    mov   esi, r12d
    lea   rdx, [rip + cmp_col_u32]
    lea   rcx, [rip + nums]
    lea   r8, [rip + scratch]
    call  argsort
    say   t_out
    lea   rdi, [rip + idx]
    mov   esi, r12d
    call  put_array
    jmp   .L_start_exit
.L_start_bad:
    say   t_bad
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
