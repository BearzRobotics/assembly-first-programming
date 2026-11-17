# fixed.asm - a MIN-HEAP of 32-bit numbers in an array: the smallest number must always come out first. Room for 64 numbers.
# Commands, one per line:
#   e N   push the number N          x   pop the smallest and print it          p   print the array
# The heap rule: every element is <= its children (parent of i is (i-1)/2, children are 2i+1 and 2i+2).
# Build: make    Run: printf 'e 5\ne 3\ne 8\nx\nx\nx\n' | ./broken      (it should print 3, 5, 8)
.intel_syntax noprefix

.globl _start
.include "io.inc"

.equ CAPACITY, 64

.data
defstr m_pushed, "pushed "
defstr m_popped, "popped "
defstr m_empty, "empty\n"
defstr m_full, "full\n"
defstr m_array, "array:"
defstr m_bad, "unknown command\n"
defstr m_space, " "
defstr m_nl, "\n"

.bss
heap:   .skip 4 * CAPACITY
count:  .skip 4
line:   .skip 64

.text
# push(edi = value) -> eax = 1, or 0 if full
push_value:
    mov   eax, [rip + count]
    cmp   eax, offset CAPACITY
    jae   .Lpush_full
    lea   rsi, [rip + heap]
    mov   ecx, eax                  # ecx = index of the new element
    inc   dword ptr [rip + count]
.Lsift_up:
    test  ecx, ecx
    jz    .Lplace
    lea   edx, [rcx - 1]
    shr   edx, 1                    # the parent
    mov   r8d, [rsi + rdx*4]
    cmp   r8d, edi
    jbe   .Lplace                   # parent <= value: done
    mov   [rsi + rcx*4], r8d        # the parent moves down
    mov   ecx, edx
    jmp   .Lsift_up
.Lplace:
    mov   [rsi + rcx*4], edi
    mov   eax, 1
    ret
.Lpush_full:
    xor   eax, eax
    ret

# pop() -> eax = 1 and edx = the smallest number, or eax = 0 if the heap is empty
pop_value:
    mov   eax, [rip + count]
    test  eax, eax
    jz    .Lpop_empty
    lea   rsi, [rip + heap]
    mov   edx, [rsi]                # the smallest: the root
    dec   eax
    mov   [rip + count], eax        # eax = the new count = index of the old last element
    mov   edi, [rsi + rax*4]        # the old last element: it goes to the root and sinks
    xor   ecx, ecx                  # ecx = the hole's index, starting at the root
.Lsift_down:
    lea   r8d, [rcx*2 + 1]          # the left child
    cmp   r8d, eax
    jae   .Lplace_down              # no children: done
    mov   r9d, [rsi + r8*4]
    lea   r10d, [r8 + 1]            # the right child
    cmp   r10d, eax
    jae   .Lone_child               # there is no right child
    cmp   [rsi + r10*4], r9d
    jae   .Lone_child               # the right child is not smaller than the left one
    mov   r8d, r10d                 # the right child is the smaller: follow it
    mov   r9d, [rsi + r8*4]
.Lone_child:
    cmp   edi, r9d
    jbe   .Lplace_down              # value <= its child: done
    mov   [rsi + rcx*4], r9d        # the child moves up
    mov   ecx, r8d                  # the hole moves down
    jmp   .Lsift_down
.Lplace_down:
    mov   [rsi + rcx*4], edi
    mov   eax, 1
    ret
.Lpop_empty:
    xor   eax, eax
    ret

_start:
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_unknown
    mov   r12, rax
    movzx ebx, byte ptr [rip + line]
    cmp   bl, 'e'
    je    .L_start_push
    cmp   r12, 1
    jne   .L_start_unknown
    cmp   bl, 'x'
    je    .L_start_pop
    cmp   bl, 'p'
    je    .L_start_print
.L_start_unknown:
    say   m_bad
    jmp   .L_start_read
.L_start_push:
    cmp   r12, 3
    jb    .L_start_unknown
    lea   rdi, [rip + line + 2]
    lea   rsi, [r12 - 2]
    call  parse_uint
    test  edx, edx
    jnz   .L_start_unknown
    mov   r13d, eax
    mov   edi, eax
    call  push_value
    test  eax, eax
    jz    .L_start_is_full
    say   m_pushed
    mov   edi, r13d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_is_full:
    say   m_full
    jmp   .L_start_read
.L_start_pop:
    call  pop_value
    test  eax, eax
    jz    .L_start_is_empty
    mov   r13d, edx
    say   m_popped
    mov   edi, r13d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_is_empty:
    say   m_empty
    jmp   .L_start_read
.L_start_print:
    say   m_array
    xor   ebx, ebx
.L_start_print_next:
    cmp   ebx, [rip + count]
    jae   .L_start_print_done
    say   m_space
    lea   rax, [rip + heap]
    mov   edi, [rax + rbx*4]
    call  write_num
    inc   ebx
    jmp   .L_start_print_next
.L_start_print_done:
    say   m_nl
    jmp   .L_start_read
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
