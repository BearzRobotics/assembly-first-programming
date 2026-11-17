# hello.asm - the smallest UEFI application: print one line on the firmware's console and return.
# Everything it needs comes from the two arguments the firmware passes to efi_main:
#   rcx = the handle of this program (EFI_HANDLE ImageHandle)      rdx = the System Table (EFI_SYSTEM_TABLE *SystemTable)
.intel_syntax noprefix
.globl efi_main

.text
efi_main:
    sub   rsp, 40                   # 32 bytes of shadow space for the callee, and 8 more: rsp was 8 mod 16 at entry (the return address)
    mov   rcx, [rdx + 64]           # SystemTable->ConOut: an EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *
    lea   rdx, [rip + msg]          # second argument: the string
    call  [rcx + 8]                 # ConOut->OutputString(ConOut, msg): the first argument is the protocol itself, like 'this'
    xor   eax, eax                  # return EFI_SUCCESS (0)
    add   rsp, 40
    ret

.section .rdata,"dr"
msg: .short 'H','e','l','l','o',',',' ','f','i','r','m','w','a','r','e','!',13,10,0   # UCS-2: 16 bits per character, CR LF, then 0
