/* ch28_hello.c - Chapter 28 in C: the hello of hello.asm. A freestanding UEFI application: no C library, no main().
 * __attribute__((ms_abi)) says "call and be called with the Microsoft x64 convention" (rcx, rdx, r8, r9); clang for the
 * x86_64-pc-windows-msvc target would use it anyway, and a Linux target needs the attribute. -fshort-wchar makes char16 literals 16 bits. */
typedef unsigned short CHAR16;
typedef unsigned long long UINTN;
typedef struct TextOutput TextOutput;
struct TextOutput {
    void *Reset;
    UINTN (__attribute__((ms_abi)) *OutputString)(TextOutput *This, const CHAR16 *String);
};
typedef struct {
    char Hdr[24];
    CHAR16 *FirmwareVendor;
    unsigned FirmwareRevision;
    void *ConsoleInHandle;
    void *ConIn;
    void *ConsoleOutHandle;
    TextOutput *ConOut;
} SystemTable;

UINTN __attribute__((ms_abi)) efi_main(void *image, SystemTable *st) {
    static const CHAR16 msg[] = u"Hello from C!\r\n";
    st->ConOut->OutputString(st->ConOut, msg);
    return 0;
}
