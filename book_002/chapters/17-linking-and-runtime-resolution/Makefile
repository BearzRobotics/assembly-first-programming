# Chapter 17: Linking and Runtime Resolution. Pinned: GCC 15.2.0, GNU ld 2.46, glibc 2.43, patchelf, gdb 17.1 (Ubuntu 26.04).
CC     := gcc
CFLAGS := -O0 -fno-stack-protector -fcf-protection=none -no-pie

PROGS := out/lazy out/lazy_now out/lazy_static out/pie_hello out/clock out/greeter_key out/greeter out/ctor out/plughost_key out/plughost out/libuser out/libuser_old out/clock_static
LIBS  := out/libshim_time.so out/libshim_getenv.so out/libgreet.so out/libshout.so out/lib/libmylib.so out/alt/libmylib.so

all: $(PROGS) $(LIBS)

out out/lib out/alt:
	mkdir -p $@

# lazy binding (the PLT stub resolves puts at the first call) and, for contrast, binding at start-up and a static program
out/lazy: samples/lazy.c | out
	$(CC) $(CFLAGS) -Wl,-z,lazy -Wl,-z,norelro -o $@ $<
out/lazy_now: samples/lazy.c | out
	$(CC) $(CFLAGS) -Wl,-z,now -o $@ $<
out/lazy_static: samples/lazy.c | out
	$(CC) $(CFLAGS) -static -o $@ $<
out/pie_hello: samples/lazy.c | out
	$(CC) -O0 -fno-stack-protector -fcf-protection=none -pie -o $@ $<

out/clock: samples/clock.c | out
	$(CC) $(CFLAGS) -o $@ $<
out/libshim_time.so: samples/shim_time.c | out
	$(CC) -O0 -fPIC -shared -o $@ $<

out/libshim_getenv.so: samples/shim_getenv.c | out
	$(CC) -O0 -fPIC -shared -o $@ $< -ldl

out/greeter_key: samples/greeter.c | out
	$(CC) $(CFLAGS) -O1 -o $@ $<
out/greeter: out/greeter_key
	strip -o $@ $<

out/ctor: samples/ctor.c | out
	$(CC) $(CFLAGS) -o $@ $<

out/libgreet.so: samples/libgreet.c | out
	$(CC) -O1 -fPIC -shared -o $@ $<
out/libshout.so: samples/libshout.c | out
	$(CC) -O1 -fPIC -shared -o $@ $<
out/plughost_key: samples/plughost.c | out
	$(CC) $(CFLAGS) -O1 -o $@ $<
out/plughost: out/plughost_key
	strip -o $@ $<

out/lib/libmylib.so: samples/mylib.c | out/lib
	$(CC) -O1 -fPIC -shared -Wl,-soname,libmylib.so -o $@ $<
out/alt/libmylib.so: samples/mylib_alt.c | out/alt
	$(CC) -O1 -fPIC -shared -Wl,-soname,libmylib.so -o $@ $<
out/libuser: samples/libuser.c out/lib/libmylib.so | out
	$(CC) $(CFLAGS) -o $@ $< -Lout/lib -lmylib
	patchelf --set-rpath '$$ORIGIN/lib' $@

out/libuser_old: out/libuser
	cp $< $@
	patchelf --force-rpath --set-rpath '$$ORIGIN/lib' $@

out/clock_static: samples/clock.c | out
	$(CC) $(CFLAGS) -static -o $@ $<

clean:
	rm -rf out

test: all
	python3 -I ../../exercises/solutions/ch17/check_ch17.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/17-linking-and-runtime-resolution

readme:
	python3 fill_blocks.py
