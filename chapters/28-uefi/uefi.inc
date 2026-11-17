# uefi.inc - what every program of Chapter 28 shares: the offsets of the firmware's tables, and five small routines.
# A UEFI application is PE32+ code that the firmware calls as   EFI_STATUS efi_main(EFI_HANDLE image, EFI_SYSTEM_TABLE *st)
# with the MICROSOFT x64 convention: arguments in rcx, rdx, r8, r9, then on the stack ABOVE 32 bytes of "shadow space" that the
# CALLER reserves; rax is the result; rbx, rbp, rdi, rsi, r12-r15 belong to the caller; rsp is a multiple of 16 at every call.
.intel_syntax noprefix

# ---- EFI_SYSTEM_TABLE (UEFI specification, section 4.3)
.equ ST_REVISION,        8          # Hdr.Revision (UINT32); the header is 24 bytes
.equ ST_FIRMWARE_VENDOR, 24         # CHAR16 *
.equ ST_FIRMWARE_REV,    32         # UINT32
.equ ST_CONIN,           48         # EFI_SIMPLE_TEXT_INPUT_PROTOCOL *
.equ ST_CONOUT,          64         # EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *
.equ ST_RUNTIME,         88         # EFI_RUNTIME_SERVICES *
.equ ST_BOOT,            96         # EFI_BOOT_SERVICES *
# ---- EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL (section 12.4): every entry is a function pointer, the first argument is the protocol itself
.equ OUT_OUTPUT_STRING,  8
.equ OUT_SET_ATTRIBUTE,  40
.equ OUT_CLEAR_SCREEN,   48
# ---- EFI_SIMPLE_TEXT_INPUT_PROTOCOL (section 12.3)
.equ IN_READ_KEY,        8
.equ IN_WAIT_FOR_KEY,    16         # an EFI_EVENT, not a function
# ---- EFI_BOOT_SERVICES (section 7)
.equ BS_GET_MEMORY_MAP,  56
.equ BS_WAIT_FOR_EVENT,  96
.equ BS_STALL,           248
# ---- EFI_RUNTIME_SERVICES (section 8)
.equ RT_GET_TIME,        24
.equ RT_RESET_SYSTEM,    104
.equ RESET_COLD,         0
.equ RESET_WARM,         1
.equ RESET_SHUTDOWN,     2
# ---- text colors for SetAttribute: foreground in bits 0-3, background in bits 4-6
.equ EFI_WHITE,          0x0F
.equ EFI_YELLOW,         0x0E
.equ EFI_LIGHTGRAY,      0x07

.data
systab: .quad 0                    # the System Table pointer we were given
conout:  .quad 0
conin:   .quad 0
bs:      .quad 0
rt:      .quad 0
hexdigits: .ascii "0123456789abcdef"

.text
# uefi_init(rcx = image handle, rdx = system table): remember the tables. Call it first.
uefi_init:
    mov   [rip + systab], rdx
    mov   rax, [rdx + ST_CONOUT]
    mov   [rip + conout], rax
    mov   rax, [rdx + ST_CONIN]
    mov   [rip + conin], rax
    mov   rax, [rdx + ST_BOOT]
    mov   [rip + bs], rax
    mov   rax, [rdx + ST_RUNTIME]
    mov   [rip + rt], rax
    ret

# put_ucs(rcx = pointer to a UCS-2 string ending in 0): print what the firmware gave us (e.g. its vendor name) as it is
put_ucs:
    sub   rsp, 40                   # 32 bytes of shadow space, and 8 more so that rsp is a multiple of 16 at the call
    mov   rdx, rcx
    mov   rcx, [rip + conout]       # first argument: the protocol itself (like 'this')
    call  [rcx + OUT_OUTPUT_STRING] # OutputString(ConOut, string)
    add   rsp, 40
    ret

# puta(rcx = pointer to an ASCII string ending in 0): our own text is ASCII, UEFI wants UCS-2 (16 bits per character), and a line
# ends with CR LF: convert a piece at a time into a buffer on the stack and print it. "\n" in the source becomes CR LF.
.macro FLUSH
    mov   word ptr [rdi], 0
    mov   rcx, [rip + conout]
    lea   rdx, [rsp + 32]
    call  [rcx + OUT_OUTPUT_STRING]
    lea   rdi, [rsp + 32]
.endm
puta:
    push  rbx
    push  rsi
    push  rdi
    sub   rsp, 544                  # 32 shadow + 512 buffer (256 characters); 3 pushes + 544 keeps rsp a multiple of 16
    mov   rsi, rcx
    lea   rdi, [rsp + 32]
.Lputa_next:
    movzx eax, byte ptr [rsi]
    inc   rsi
    test  eax, eax
    jz    .Lputa_done
    cmp   eax, 10
    jne   .Lputa_store
    mov   word ptr [rdi], 13        # CR before every LF
    add   rdi, 2
.Lputa_store:
    mov   [rdi], ax
    add   rdi, 2
    lea   rax, [rsp + 32 + 500]
    cmp   rdi, rax
    jb    .Lputa_next
    FLUSH
    jmp   .Lputa_next
.Lputa_done:
    FLUSH
    add   rsp, 544
    pop   rdi
    pop   rsi
    pop   rbx
    ret

# put_dec(rcx = value): print an unsigned number in decimal
put_dec:
    sub   rsp, 56                   # entry rsp is 8 mod 16: 56 makes it a multiple of 16; 32 shadow + 24 for digits
    lea   r8, [rsp + 55]
    mov   byte ptr [r8], 0
    mov   rax, rcx
    mov   ecx, 10
.Lput_dec_digit:
    xor   edx, edx
    div   rcx                       # rax = rax / 10, rdx = the last digit
    add   dl, '0'
    dec   r8
    mov   [r8], dl
    test  rax, rax
    jnz   .Lput_dec_digit
    mov   rcx, r8
    call  puta
    add   rsp, 56
    ret

# put_dec2(ecx = value 0 to 99): print it with two digits, as in a date: 7 -> "07"
put_dec2:
    push  rbx
    sub   rsp, 32                   # entry 8 mod 16, one push: a multiple of 16; 32 bytes of shadow space
    mov   ebx, ecx
    mov   eax, ebx                  # tens digit
    xor   edx, edx
    mov   ecx, 10
    div   ecx
    mov   ebx, edx                  # ones digit
    lea   ecx, [rax + '0']
    call  put_char
    lea   ecx, [rbx + '0']
    call  put_char
    add   rsp, 32
    pop   rbx
    ret

# put_hex(rcx = value): print "0x" and the value in hexadecimal, without leading zeros
put_hex:
    sub   rsp, 56
    lea   r8, [rsp + 55]
    mov   byte ptr [r8], 0
    lea   r9, [rip + hexdigits]
    mov   rax, rcx
.Lput_hex_digit:
    mov   edx, eax
    and   edx, 15
    mov   dl, [r9 + rdx]
    dec   r8
    mov   [r8], dl
    shr   rax, 4
    jnz   .Lput_hex_digit
    mov   byte ptr [r8 - 1], 'x'
    mov   byte ptr [r8 - 2], '0'
    lea   rcx, [r8 - 2]
    call  puta
    add   rsp, 56
    ret

# put_char(ecx = a character code): print one UCS-2 character (the keyboard gives us characters, so we echo them ourselves)
put_char:
    sub   rsp, 56                   # 32 shadow + a two-character string (the character and a 0) + padding
    mov   [rsp + 32], cx
    mov   word ptr [rsp + 34], 0
    lea   rdx, [rsp + 32]
    mov   rcx, [rip + conout]
    call  [rcx + OUT_OUTPUT_STRING]
    add   rsp, 56
    ret

# wait_key() -> eax = the Unicode character of the next key, edx = its scan code (a key with no character, such as an arrow or
# Delete, has eax = 0 and a scan code: the terminal's Backspace key arrives as scan code 8, "Delete")
wait_key:
    sub   rsp, 72                   # 32 shadow + 8 event array + 8 index + 4 key (+ padding)
    mov   rax, [rip + conin]
    mov   rax, [rax + IN_WAIT_FOR_KEY]
    mov   [rsp + 32], rax           # an array of one event
    mov   ecx, 1                    # WaitForEvent(1, &events, &index)
    lea   rdx, [rsp + 32]
    lea   r8, [rsp + 40]
    mov   rax, [rip + bs]
    call  [rax + BS_WAIT_FOR_EVENT]
    mov   rcx, [rip + conin]        # ReadKeyStroke(ConIn, &key)
    lea   rdx, [rsp + 48]
    call  [rcx + IN_READ_KEY]
    movzx edx, word ptr [rsp + 48]  # EFI_INPUT_KEY is { UINT16 ScanCode; CHAR16 UnicodeChar; }
    movzx eax, word ptr [rsp + 50]
    add   rsp, 72
    ret

# power_off(): never returns. ResetSystem(EfiResetShutdown, EFI_SUCCESS, 0, NULL)
power_off:
    sub   rsp, 40
    mov   ecx, RESET_SHUTDOWN
    xor   edx, edx
    xor   r8d, r8d
    xor   r9d, r9d
    mov   rax, [rip + rt]
    call  [rax + RT_RESET_SYSTEM]
    add   rsp, 40                   # not reached on a machine that obeys
    ret
