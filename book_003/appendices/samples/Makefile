# The checked examples of Book 3's Appendices B onward. Pinned: Zig 0.17.1, gcc 15.2.0 (Ubuntu), QEMU, util-linux sfdisk.
ZIG := zig
TARGETS := x86_64-linux-musl aarch64-linux-musl riscv64-linux-musl arm-linux-musleabihf x86_64-windows wasm32-wasi
all: out/layout-c out/layout-zig out/cabi out/sysnums out/uefi_hello.efi out/boot-dbg.img out/boot-ser.img \
     out/disk.img out/gpt.img out/ext.img out/fat.img out/syn.pcap out/bad.pcap $(addprefix out/hello-,$(TARGETS)) zigref out/layout-a64 out/layout-win.exe
out:
	mkdir -p out
out/layout-c: layout.c | out
	gcc -O1 -o $@ $<
out/layout-zig: layout.zig | out
	$(ZIG) build-exe $< -O ReleaseSmall -femit-bin=$@
out/cabi_lib.o: cabi_lib.zig | out
	$(ZIG) build-obj $< -O ReleaseSmall -femit-bin=$@
out/cabi: out/cabi_lib.o cabi_main.c
	gcc -o $@ out/cabi_lib.o cabi_main.c
out/sysnums: sysnums.zig | out
	$(ZIG) build-exe $< -O ReleaseSmall -femit-bin=$@
out/uefi_hello.efi: uefi_hello.zig | out
	$(ZIG) build-exe $< -target x86_64-uefi -O ReleaseSmall -femit-bin=$@
out/boot-dbg.img: mkboot.py | out
	python3 -I mkboot.py $@
out/boot-ser.img: mkboot.py | out
	python3 -I mkboot.py $@ 0x3f8
out/disk.img: | out
	rm -f $@; truncate -s 64M $@
	printf 'label: dos\nstart=2048, size=32768, type=83\nstart=34816, size=32768, type=c\n' | sfdisk -q $@
out/gpt.img: | out
	rm -f $@; truncate -s 16M $@
	printf 'label: gpt\nstart=2048, size=8192, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4\nstart=10240, size=4096, type=U\n' | sfdisk -q $@
out/ext.img: | out
	rm -f $@; truncate -s 8M $@; mkfs.ext4 -q -F $@
out/fat.img: | out
	rm -f $@; truncate -s 32M $@; mkfs.fat -F 16 -n BOOK3 $@ >/dev/null
out/syn.pcap: mkpacket.py | out
	python3 -I mkpacket.py $@ >/dev/null
out/bad.pcap: out/syn.pcap
	python3 -I -c "d=bytearray(open('$<','rb').read()); d[-1]^=1; open('$@','wb').write(d)"
out/hello-%: hello_cross.zig | out
	$(ZIG) build-exe $< -target $* -O ReleaseSmall -femit-bin=$@
out/layout-a64: layout.c | out
	$(ZIG) cc -target aarch64-linux-musl -static $< -o $@
out/layout-win.exe: layout.c | out
	$(ZIG) cc -target x86_64-windows-gnu $< -o $@
zigref:
	cd zigref && $(ZIG) build test --summary none
clean:
	rm -rf out zigref/.zig-cache zigref/zig-out
.PHONY: all clean zigref
