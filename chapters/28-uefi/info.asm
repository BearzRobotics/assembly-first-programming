# info.asm - a firmware-information utility: who made the firmware, which UEFI it implements, and how the memory is divided.
# Build: make info.efi      Run: make run-info   (QEMU + OVMF, text on the terminal)
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main

.data
t_title:   .asciz "UEFI information\n"
t_vendor:  .asciz "Firmware vendor:   "
t_fwrev:   .asciz "Firmware revision: "
t_uefirev: .asciz "UEFI revision:     "
t_map:     .asciz "\nMemory map: "
t_desc:    .asciz " descriptors of "
t_bytes:   .asciz " bytes\n"
t_regions: .asciz " regions, "
t_pages:   .asciz " pages\n"
t_total:   .asciz "Usable memory (Conventional): "
t_mib:     .asciz " MiB\n"
t_press:   .asciz "\nPress any key to power off.\n"
t_nl:      .asciz "\n"
t_dot:     .asciz "."
t_colon:   .asciz ":  "
t_fail:    .asciz "GetMemoryMap failed, status "
# the fifteen memory types of the specification (section 7.2), 20 bytes each so the index selects a name
tn:        .ascii "Reserved            "
           .ascii "LoaderCode          "
           .ascii "LoaderData          "
           .ascii "BootServicesCode    "
           .ascii "BootServicesData    "
           .ascii "RuntimeServicesCode "
           .ascii "RuntimeServicesData "
           .ascii "Conventional        "
           .ascii "Unusable            "
           .ascii "ACPIReclaim         "
           .ascii "ACPIMemoryNVS       "
           .ascii "MemoryMappedIO      "
           .ascii "MemoryMappedIOPort  "
           .ascii "PalCode             "
           .ascii "Persistent          "
.equ TYPES, 15

.section .bss,"bw"
.balign 16
mapbuf:    .zero 16384
counts:    .zero 8 * TYPES
npages:    .zero 8 * TYPES
msize:     .zero 8
mkey:      .zero 8
dsize:     .zero 8
dver:      .zero 8
namebuf:   .zero 24

.text
efi_main:
    push  rbx
    push  rsi
    push  rdi
    push  r12
    sub   rsp, 32 + 8               # entry 8 mod 16, 4 pushes -> 8 mod 16, +40 -> 0 mod 16: shadow space plus the fifth argument slot
    call  uefi_init                 # rcx and rdx still hold the two arguments of efi_main
    lea   rcx, [rip + t_title]
    call  puta
    lea   rcx, [rip + t_vendor]
    call  puta
    mov   rax, [rip + systab]
    mov   rcx, [rax + ST_FIRMWARE_VENDOR]
    call  put_ucs                   # the vendor name is a UCS-2 string owned by the firmware
    lea   rcx, [rip + t_nl]
    call  puta
    lea   rcx, [rip + t_fwrev]
    call  puta
    mov   rax, [rip + systab]
    mov   ecx, [rax + ST_FIRMWARE_REV]
    call  put_hex
    lea   rcx, [rip + t_nl]
    call  puta
    lea   rcx, [rip + t_uefirev]   # Hdr.Revision = (major << 16) | (minor * 10 + patch)
    call  puta
    mov   rax, [rip + systab]
    mov   ebx, [rax + ST_REVISION]
    mov   ecx, ebx
    shr   ecx, 16
    call  put_dec
    lea   rcx, [rip + t_dot]
    call  puta
    movzx eax, bx
    xor   edx, edx
    mov   ecx, 10
    div   ecx                       # eax = minor, edx = patch
    mov   r12d, edx
    mov   ecx, eax
    call  put_dec
    lea   rcx, [rip + t_dot]
    call  puta
    mov   ecx, r12d
    call  put_dec
    lea   rcx, [rip + t_nl]
    call  puta

    # GetMemoryMap(&size, buffer, &key, &descriptor_size, &version): FIVE arguments, so the fifth goes on the stack above the shadow space
    mov   qword ptr [rip + msize], 16384
    lea   rcx, [rip + msize]
    lea   rdx, [rip + mapbuf]
    lea   r8, [rip + mkey]
    lea   r9, [rip + dsize]
    lea   rax, [rip + dver]
    mov   [rsp + 32], rax           # the fifth argument: at rsp + 32, right above the shadow space
    mov   rax, [rip + bs]
    call  [rax + BS_GET_MEMORY_MAP]
    test  rax, rax
    jz    .Lmap_ok
    mov   rbx, rax
    lea   rcx, [rip + t_fail]
    call  puta
    mov   rcx, rbx
    call  put_hex
    lea   rcx, [rip + t_nl]
    call  puta
    jmp   .Lwait
.Lmap_ok:
    lea   rcx, [rip + t_map]
    call  puta
    mov   rax, [rip + msize]
    xor   edx, edx
    div   qword ptr [rip + dsize]
    mov   rcx, rax
    call  put_dec
    lea   rcx, [rip + t_desc]
    call  puta
    mov   rcx, [rip + dsize]
    call  put_dec
    lea   rcx, [rip + t_bytes]
    call  puta
    # walk the descriptors: type at +0 (UINT32), number of pages at +24 (UINT64); the stride is the size the firmware reported
    lea   rsi, [rip + mapbuf]
    mov   rax, [rip + msize]
    xor   edx, edx
    div   qword ptr [rip + dsize]
    mov   r12, rax                  # how many descriptors
.Lwalk:
    test  r12, r12
    jz    .Lshow
    mov   eax, [rsi]                # type
    cmp   eax, TYPES
    jae   .Lwalk_next               # a type this program does not know: skip it
    lea   rcx, [rip + counts]
    inc   qword ptr [rcx + rax*8]
    mov   rdx, [rsi + 24]
    lea   rcx, [rip + npages]
    add   [rcx + rax*8], rdx
.Lwalk_next:
    add   rsi, [rip + dsize]
    dec   r12
    jmp   .Lwalk
.Lshow:
    xor   ebx, ebx                  # type number
.Lshow_type:
    cmp   ebx, TYPES
    jae   .Lshow_total
    lea   rax, [rip + counts]
    cmp   qword ptr [rax + rbx*8], 0
    je    .Lshow_next               # only the types that exist
    imul  eax, ebx, 20
    lea   rcx, [rip + tn]
    add   rcx, rax
    lea   rdx, [rip + namebuf]      # the names are not zero-terminated: copy 20 bytes and end them
    mov   r8, rcx
    xor   eax, eax
.Lcopy_name:
    mov   cl, [r8 + rax]
    mov   [rdx + rax], cl
    inc   eax
    cmp   eax, 20
    jb    .Lcopy_name
    mov   byte ptr [rdx + 20], 0
    lea   rcx, [rip + namebuf]
    call  puta
    lea   rax, [rip + counts]
    mov   rcx, [rax + rbx*8]
    call  put_dec
    lea   rcx, [rip + t_regions]
    call  puta
    lea   rax, [rip + npages]
    mov   rcx, [rax + rbx*8]
    call  put_dec
    lea   rcx, [rip + t_pages]
    call  puta
.Lshow_next:
    inc   ebx
    jmp   .Lshow_type
.Lshow_total:
    lea   rcx, [rip + t_total]
    call  puta
    lea   rax, [rip + npages]
    mov   rcx, [rax + 7 * 8]        # type 7, EfiConventionalMemory: what a program may use
    shr   rcx, 8                    # 4096-byte pages: 256 pages are 1 MiB
    call  put_dec
    lea   rcx, [rip + t_mib]
    call  puta
.Lwait:
    lea   rcx, [rip + t_press]
    call  puta
    call  wait_key
    call  power_off
    xor   eax, eax                  # EFI_SUCCESS if the firmware ever returns here
    add   rsp, 32 + 8
    pop   r12
    pop   rdi
    pop   rsi
    pop   rbx
    ret
