# ch28.mk - Chapter 28 in other languages. Run:   make -f ch28.mk ch28       (from this directory; needs QEMU, OVMF, clang, rustc, zig)
# Include it from the main Makefile with:  include ch28.mk
.RECIPEPREFIX = >
RUSTC ?= rustc --edition 2024
PEL := ld -m i386pep --subsystem 10 -e efi_main
RUN := python3 -I ../../book_001/chapters/28-uefi/qemu_uefi.py
.PHONY: ch28
ch28: | out
> @echo "######## ch28: the same UEFI hello in C, Rust and Zig, run in QEMU with OVMF"
> @clang --target=x86_64-pc-windows-msvc -ffreestanding -fno-stack-protector -fshort-wchar -O2 -c ch28_hello.c -o out/ch28_c.o && $(PEL) -o out/ch28_c.efi out/ch28_c.o && $(RUN) out/ch28_c.efi
> @$(RUSTC) --target x86_64-pc-windows-gnu -C panic=abort -C opt-level=2 --emit=obj --crate-type=lib ch28_hello.rs -o out/ch28_rs.o 2>&1 | grep -E '^error' | head -2; $(PEL) -o out/ch28_rs.efi out/ch28_rs.o && $(RUN) out/ch28_rs.efi
> @zig build-exe ch28_hello.zig -target x86_64-uefi -O ReleaseSmall -femit-bin=out/ch28_zig.efi 2>&1 | head -3; $(RUN) out/ch28_zig.efi
> @echo "--- C: the machine code of efi_main"; objdump -d -M intel out/ch28_c.o | sed -n '/<efi_main>:/,/ret/p' | tail -n +2 | cut -f3 | sed 's/ *#.*//'
> @echo "--- Rust: the machine code of efi_main"; objdump -d -M intel out/ch28_rs.o | sed -n '/<efi_main>:/,/ret/p' | tail -n +2 | cut -f3 | sed 's/ *#.*//'
out:
> @mkdir -p out
clean-ch28:
> @rm -f out/ch28_*
