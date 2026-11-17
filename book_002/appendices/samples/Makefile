# The checked examples of Appendices C to L. Pinned compilers: gcc 15.2.0 (Ubuntu), mingw-w64 gcc for the PE build.
CFLAGS_ELF := -O1 -fno-pie -no-pie -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables
all: out/appdemo-O0.o out/canary-off.o out/canary-on.o out/appdemo-stripped out/zext abi-objs out/appdemo out/appdemo-pie out/appdemo.o out/appdemo.exe out/pair.s
out:
	mkdir -p out
out/appdemo: appdemo.c | out
	gcc $(CFLAGS_ELF) -o $@ $<
out/appdemo-pie: appdemo.c | out
	gcc -O1 -o $@ $<
out/appdemo.o: appdemo.c | out
	gcc $(CFLAGS_ELF) -c -o $@ $<
out/appdemo.exe: appdemo.c | out
	x86_64-w64-mingw32-gcc -O1 -Wl,--no-insert-timestamp -o $@ $<
out/pair.s: appdemo.c | out
	gcc $(CFLAGS_ELF) -S -masm=intel -o $@ $<
clean:
	rm -rf out

abi-objs: out/abi-sysv.o out/abi-win.o
out/abi-sysv.o: abi.c | out
	gcc -O1 -fno-pie -fcf-protection=none -fno-asynchronous-unwind-tables -c -o $@ $<
out/abi-win.o: abi.c | out
	x86_64-w64-mingw32-gcc -O1 -fno-asynchronous-unwind-tables -c -o $@ $<

out/zext: zext.s | out
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -x86-asm-syntax=intel -o out/zext.o $<
	ld -o $@ out/zext.o

out/appdemo-stripped: out/appdemo
	strip -s -o $@ $<

out/appdemo-O0.o: appdemo.c | out
	gcc -O0 -fno-pie -fcf-protection=none -fno-asynchronous-unwind-tables -c -o $@ $<
out/canary-off.o: canary.c | out
	gcc -O1 -fno-pie -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables -c -o $@ $<
out/canary-on.o: canary.c | out
	gcc -O1 -fno-pie -fstack-protector-all -fcf-protection=none -fno-asynchronous-unwind-tables -c -o $@ $<
