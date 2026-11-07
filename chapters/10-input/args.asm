# args.asm - print the command-line arguments and count the environment variables.
# Build: make    Run: ./args one "two words" three
#
# When Linux starts a program, the stack holds, from rsp upward:
#   [rsp]        argc  (the number of arguments, including the program's own name)
#   [rsp + 8]    argv[0], a pointer to a zero-terminated string: the program's name as typed
#   [rsp + 16]   argv[1] ...
#   ...          a pointer that is 0 (end of argv)
#   ...          envp[0], envp[1] ...: pointers to "NAME=value" strings
#   ...          a pointer that is 0 (end of envp)
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr argc_is, "argc = "
defstr nl, "\n"
defstr arg_is, "argv["
defstr arg_mid, "] = "
defstr env_is, "environment variables: "

.text
_start:
    mov   r12, [rsp]                # r12 = argc
    lea   r13, [rsp + 8]            # r13 = address of argv[0]

    say   argc_is
    mov   edi, r12d
    call  write_num
    say   nl

    xor   ebx, ebx                  # ebx = index of the argument being printed
.L_start_next_arg:
    cmp   rbx, r12
    jae   .L_start_args_done
    say   arg_is
    mov   edi, ebx
    call  write_num
    say   arg_mid
    mov   rdi, [r13 + rbx*8]        # argv[ebx]: a pointer to the string
    call  write_z
    say   nl
    inc   ebx
    jmp   .L_start_next_arg
.L_start_args_done:
    # r13 + 8*argc is the 0 that ends argv; the environment pointers start right after it
    lea   rcx, [r13 + r12*8 + 8]    # rcx = address of envp[0]
    xor   ebx, ebx
.L_start_count_env:
    cmp   qword ptr [rcx + rbx*8], 0
    je    .L_start_env_done
    inc   ebx
    jmp   .L_start_count_env
.L_start_env_done:
    say   env_is
    mov   edi, ebx
    call  write_num
    say   nl

    mov   eax, 60
    xor   edi, edi
    syscall
