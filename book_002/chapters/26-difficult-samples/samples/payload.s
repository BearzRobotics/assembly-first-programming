# payload.s - the code that selfmod.c carries in encoded form: int hash(const char *s) { int h = 0; while (*s) h = h * 31 + *s++; return h; }
        .intel_syntax noprefix
        .text
hash:   xor     eax, eax
1:      movzx   edx, byte ptr [rdi]
        test    dl, dl
        jz      2f
        imul    eax, eax, 31
        add     eax, edx
        inc     rdi
        jmp     1b
2:      ret
