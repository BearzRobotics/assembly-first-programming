# One function, four languages, ONE linker.  main.asm (llvm-mc) calls c_add (C), rust_add (Rust), and zig_add (Zig).
# Needs: llvm-mc, ld, gcc, rustc, zig.  Tested with GCC 15.2, rustc 1.99.1 (edition 2024), Zig 0.17.0.
all: mixed

mixed: main.o c_add.o rust_add.o zig_add.o
	ld -o mixed main.o c_add.o rust_add.o zig_add.o

main.o: main.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

c_add.o: c_add.c
	gcc -O2 -c -o $@ $<

rust_add.o: rust_add.rs
	rustc --edition 2024 --crate-type=lib --emit=obj -C opt-level=2 -C panic=abort -o $@ $<

zig_add.o: zig_add.zig
	zig build-obj -O ReleaseSmall -fno-stack-check -femit-bin=$@ $<

# The symbols each language's object file exports
nm: c_add.o rust_add.o zig_add.o
	@for o in c_add rust_add zig_add; do echo "--- $$o.o"; nm $$o.o | grep -v ' [rRnN] '; done

# Rust renames ("mangles") functions unless told not to; compare opt-level 0 (kept, mangled) with 2 (dropped).
mangle:
	rustc --edition 2024 --crate-type=lib --emit=obj -C opt-level=0 -C panic=abort -o rust_mangled.o rust_mangled.rs
	nm -C rust_mangled.o | grep -v ' [rRnN] '

# C: "static" makes a function local to its file: lowercase t in nm.
cstatic: two.o
	nm two.o

two.o: two.c
	gcc -O0 -c -o $@ $<

# C: the linker error for a missing definition (this command is EXPECTED to fail)
cerror:
	-gcc use.c -o use

# The other direction: Zig and Rust call a function written in assembly (asm_double), through THEIR `extern`.
twoway: main2.o asm_double.o zig_quad.o rust_quad.o
	ld -o twoway main2.o asm_double.o zig_quad.o rust_quad.o

main2.o: main2.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

asm_double.o: asm_double.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

zig_quad.o: zig_quad.zig
	zig build-obj -O ReleaseSmall -fno-stack-check -femit-bin=$@ $<

rust_quad.o: rust_quad.rs
	rustc --edition 2024 --crate-type=lib --emit=obj -C opt-level=2 -C panic=abort -o $@ $<

# Dynamic linking: the program NEEDS libgreetlib.so at start-up. Run `make so`, then see what happens without it.
libgreetlib.so: greetlib.c
	gcc -shared -fPIC -o $@ $<

useso: useso.c libgreetlib.so
	gcc -o $@ useso.c -L. -lgreetlib -Wl,-rpath,'$$ORIGIN'

so: useso
	readelf -d useso | grep -E 'NEEDED|RUNPATH'
	./useso
	mv libgreetlib.so libgreetlib.so.moved
	-./useso
	mv libgreetlib.so.moved libgreetlib.so

clean:
	rm -rf mixed twoway useso *.o *.so use .zig-cache zig-out

.PHONY: all nm mangle cstatic cerror twoway so clean
