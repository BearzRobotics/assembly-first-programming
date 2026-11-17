#!/bin/bash
# initramfs.sh: boot a real Linux kernel with nothing but our Zig /init in an initial RAM filesystem, and show the lines
# /init prints. Needs a kernel image you can READ: Ubuntu installs /boot/vmlinuz-* readable by root only, so copy one:
#     sudo install -m 644 /boot/vmlinuz-$(uname -r) ~/vmlinuz && export KERNEL=~/vmlinuz
# Without a readable kernel the script replays transcripts/initramfs.txt (a real run, stored) and says so on stderr.
cd "$(dirname "$0")" || exit 2
KERNEL=${KERNEL:-/boot/vmlinuz-$(uname -r)}
if [ ! -r "$KERNEL" ]; then
    echo "initramfs.sh: $KERNEL is not readable: replaying transcripts/initramfs.txt" >&2
    cat transcripts/initramfs.txt
    exit 0
fi
./mkinitramfs.sh
ACCEL=tcg; [ -r /dev/kvm ] && [ -w /dev/kvm ] && ACCEL=kvm
timeout "${TIMEOUT:-120}" qemu-system-x86_64 -accel $ACCEL -m 128 -kernel "$KERNEL" -initrd out/initramfs.cpio.gz \
    -append "console=ttyS0 quiet panic=-1 rdinit=/init" -display none -serial stdio -no-reboot < /dev/null 2>&1 \
    | tr -d '\r' | tee out/initramfs.log | grep '^init:'
