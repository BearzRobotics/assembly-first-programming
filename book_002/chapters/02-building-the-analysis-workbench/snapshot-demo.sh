#!/bin/bash
# snapshot-demo.sh - the idea behind "snapshots and disposable environments", with nothing but qemu-img and qemu-io:
# a read-only BASE disk image and a throw-away OVERLAY on top of it. Everything the "machine" writes lands in the
# overlay; deleting the overlay returns you to the base, byte for byte. Works in a temporary directory.
set -e
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
cd "$d"
qemu-img create -q -f raw base.img 1M
h() { sha256sum base.img | cut -c1-12; }
echo "base image sha256 (first 12):        $(h)"
qemu-img create -q -f qcow2 -b base.img -F raw overlay.qcow2
echo "overlay: $(qemu-img info overlay.qcow2 | grep -E '^(file format|backing file):' | sed 's/^[a-z ]*: //' | paste -sd, | sed 's/,/, backing file /')"
qemu-io -c 'write -P 0xAA 0 4096' overlay.qcow2 >/dev/null
echo "after 4 KiB written through the overlay: $(h)  (base untouched)"
echo "the overlay reads back the new data:     $(qemu-io -c 'read -P 0xAA 0 4096' overlay.qcow2 | grep -o 'read 4096/4096 bytes')"
rm overlay.qcow2
echo "after deleting the overlay:              $(h)  (the same base)"
