# cli.inc - the command line of the OSE character manager (Chapter 21): options, the usage text, and error exits.
#
#   character                 start with the four built-in characters
#   character FILE            start with the party loaded from FILE (a save file: see persist.inc)
#   character --help | -h     print the usage on standard output, exit 0
#   character --version | -V  print the version on standard output, exit 0
#   character -- FILE         "--" ends the options: FILE may begin with "-"
#
# Exit statuses (the whole program):  0 normal end (quit, or end of input)        1 cannot continue: memory, FILE unreadable
#                                    or rejected, or the output cannot be written  2 wrong command line  70 internal error
#                                    (a debug build's invariant check failed)
# Problems with the COMMAND LINE or the output itself go to standard ERROR (descriptor 2). Everything said inside a session, errors
# included ("Could not read ..."), stays on standard output, so a recorded session reads like the conversation it was.
.intel_syntax noprefix

.data
usage_text: .asciz "Usage: character [FILE]\n       character --help | --version\n"
help_text:  .asciz "Keeps a small party of characters. Reads one command per line from standard input.\nFILE is a save file to load at start. Exit status: 0 ok, 1 cannot continue, 2 bad command line.\n"
version_text: .asciz "ose-character 1.0 (Assembly-First Programming)\n"
e_prefix:   .asciz "character: "
e_unknown:  .asciz "unknown option "
e_toomany:  .asciz "too many arguments\n"
e_output:   .asciz "character: cannot write output\n"
e_load:     .asciz "character: cannot start with "
e_nl:       .asciz "\n"
s_help:     .asciz "--help"
s_h:        .asciz "-h"
s_version:  .asciz "--version"
s_V:        .asciz "-V"
s_dashdash: .asciz "--"

.text

# err_z(rdi = zero-terminated text): write it to standard error. Uses the raw system call so it cannot recurse into
# write_buf; its own failure is ignored (nothing else can be done about it).
err_z:
    push  rdi
    call  strlen
    pop   rsi
    mov   rdx, rax
    mov   edi, 2
    mov   eax, 1
    syscall
    ret

# die(edi = exit status): leave at once. (A function that never returns.)
die:
    mov   eax, 231                  # exit_group
    syscall

# output_failed: called by write_buf (CHECKED_OUTPUT build) when standard output cannot be written.
output_failed:
    lea   rdi, [rip + e_output]
    call  err_z
    mov   edi, 1
    jmp   die

# cstr_equal(rdi, rsi = two zero-terminated strings) -> eax = 1 if they are equal, else 0
cstr_equal:
.Lcstr_equal_next:
    mov   al, [rdi]
    cmp   al, [rsi]
    jne   .Lcstr_equal_no
    test  al, al
    jz    .Lcstr_equal_yes
    inc   rdi
    inc   rsi
    jmp   .Lcstr_equal_next
.Lcstr_equal_yes:
    mov   eax, 1
    ret
.Lcstr_equal_no:
    xor   eax, eax
    ret

# usage_error(rdi = message prefix text or 0, rsi = the offending argument or 0): print the problem and the usage on stderr, exit 2
usage_error:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12, rsi
    lea   rdi, [rip + e_prefix]
    call  err_z
    mov   rdi, rbx
    call  err_z
    test  r12, r12
    jz    .Lusage_error_usage
    mov   rdi, r12
    call  err_z
    lea   rdi, [rip + e_nl]
    call  err_z
.Lusage_error_usage:
    lea   rdi, [rip + usage_text]
    call  err_z
    mov   edi, 2
    jmp   die

# parse_args(edi = argc, rsi = argv) -> rax = the FILE argument, or 0 if there is none
# Handles --help and --version itself (they exit). A bad command line exits with status 2.
parse_args:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   r12d, edi                 # argc
    mov   r13, rsi                  # argv
    xor   r14d, r14d                # the FILE found so far (0 = none)
    xor   r15d, r15d                # 1 once "--" has been seen
    mov   ebx, 1                    # i = 1: argv[0] is the program's own name
.Lparse_args_next:
    cmp   ebx, r12d
    jge   .Lparse_args_done
    mov   rdi, [r13 + rbx*8]        # rdi = argv[i]
    test  r15d, r15d
    jnz   .Lparse_args_file         # after "--", everything is a file name
    cmp   byte ptr [rdi], '-'
    jne   .Lparse_args_file
    cmp   byte ptr [rdi + 1], 0
    je    .Lparse_args_file         # a lone "-" is a file name, not an option
    push  rdi
    lea   rsi, [rip + s_help]
    call  cstr_equal
    test  eax, eax
    jnz   .Lparse_args_help
    mov   rdi, [rsp]
    lea   rsi, [rip + s_h]
    call  cstr_equal
    test  eax, eax
    jnz   .Lparse_args_help
    mov   rdi, [rsp]
    lea   rsi, [rip + s_version]
    call  cstr_equal
    test  eax, eax
    jnz   .Lparse_args_version
    mov   rdi, [rsp]
    lea   rsi, [rip + s_V]
    call  cstr_equal
    test  eax, eax
    jnz   .Lparse_args_version
    mov   rdi, [rsp]
    lea   rsi, [rip + s_dashdash]
    call  cstr_equal
    pop   rdi
    test  eax, eax
    jnz   .Lparse_args_dashdash
    lea   rdi, [rip + e_unknown]    # anything else that starts with "-" is an unknown option
    mov   rsi, [r13 + rbx*8]
    call  usage_error               # does not return
.Lparse_args_dashdash:
    mov   r15d, 1
    inc   ebx
    jmp   .Lparse_args_next
.Lparse_args_file:
    test  r14, r14
    jnz   .Lparse_args_toomany
    mov   r14, rdi
    inc   ebx
    jmp   .Lparse_args_next
.Lparse_args_toomany:
    lea   rdi, [rip + e_toomany]
    xor   esi, esi
    call  usage_error
.Lparse_args_help:
    add   rsp, 8                    # drop the pushed argument
    lea   rdi, [rip + usage_text]   # help goes to standard OUTPUT: the user asked for it
    call  write_z
    lea   rdi, [rip + help_text]
    call  write_z
    xor   edi, edi
    call  die
.Lparse_args_version:
    add   rsp, 8
    lea   rdi, [rip + version_text]
    call  write_z
    xor   edi, edi
    call  die
.Lparse_args_done:
    mov   rax, r14
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret
