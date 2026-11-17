# deposit.asm - five deposits into an account; the exit status is the final balance (150).
# Build: make    Run: ./deposit; echo $?
# A program for learning WATCHPOINTS: stop whenever `balance` changes and see which instruction changed it.
.intel_syntax noprefix

.globl _start

.data
balance: .long 100

.text
_start:
    mov   ecx, 5
.L_start_again:
    mov   edi, 10
    call  deposit
    dec   ecx
    jnz   .L_start_again
    mov   edi, [rip + balance]      # exit status = the balance
    mov   eax, 60
    syscall

# deposit(edi = amount): add the amount to the balance
deposit:
    add   [rip + balance], edi
    ret
