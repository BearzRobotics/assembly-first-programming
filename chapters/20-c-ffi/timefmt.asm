# timefmt.asm: time_t and struct tm are records (Chapter 12), laid out by the C library's header <time.h>.
# gmtime_r fills a struct tm from a time_t; strftime formats one. A fixed time_t keeps the output repeatable.
.intel_syntax noprefix

.equ TM_SEC,   0                    # int tm_sec
.equ TM_MIN,   4                    # int tm_min
.equ TM_HOUR,  8                    # int tm_hour
.equ TM_MDAY,  12                   # int tm_mday
.equ TM_MON,   16                   # int tm_mon   (0 = January!)
.equ TM_YEAR,  20                   # int tm_year  (years since 1900!)
.equ TM_WDAY,  24                   # int tm_wday  (0 = Sunday)
.equ TM_YDAY,  28
.equ TM_ISDST, 32
.equ TM_GMTOFF, 40                  # long tm_gmtoff (offset 36 is padding: a long needs an 8-byte boundary)
.equ TM_ZONE,  48                   # const char *tm_zone
.equ TM_SIZE,  56

.set STAMP, 1000000000              # 2001-09-09 01:46:40 UTC, a famous round number

.section .rodata
fmt_tm:  .asciz "tm: year field %d, month field %d, day %d, weekday %d, day of year %d\n"
fmt_str: .asciz "%A, %d %B %Y, %H:%M:%S"
out:     .asciz "strftime: %s (%zu bytes)\n"

.text
.globl main
main:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, 8 + 8 + TM_SIZE + 64 # time_t (8) + struct tm (56) + text buffer (64) + 8 for the alignment of rbx
    # locals: [rbp-16] = time_t, [rbp-72 .. rbp-17] = struct tm, [rbp-136 ...] = text
    mov   qword ptr [rbp - 16], STAMP
    lea   rdi, [rbp - 16]           # gmtime_r(const time_t *t, struct tm *result)
    lea   rsi, [rbp - 16 - TM_SIZE]
    call  gmtime_r@PLT
    lea   rbx, [rbp - 16 - TM_SIZE] # rbx -> the struct tm

    lea   rdi, [rip + fmt_tm]
    mov   esi, [rbx + TM_YEAR]
    mov   edx, [rbx + TM_MON]
    mov   ecx, [rbx + TM_MDAY]
    mov   r8d, [rbx + TM_WDAY]
    mov   r9d, [rbx + TM_YDAY]
    xor   eax, eax
    call  printf@PLT

    lea   rdi, [rbp - 16 - TM_SIZE - 64]   # strftime(char *s, size_t max, const char *format, const struct tm *tm)
    mov   esi, 64
    lea   rdx, [rip + fmt_str]
    mov   rcx, rbx
    call  strftime@PLT              # returns the number of bytes written, not counting the NUL
    mov   rdx, rax
    lea   rdi, [rip + out]
    lea   rsi, [rbp - 16 - TM_SIZE - 64]
    xor   eax, eax
    call  printf@PLT

    xor   eax, eax
    mov   rbx, [rbp - 8]
    leave
    ret
