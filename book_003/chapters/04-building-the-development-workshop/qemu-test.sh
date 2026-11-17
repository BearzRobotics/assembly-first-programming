#!/bin/bash
# qemu-test.sh IMAGE EXPECTED_STATUS [EXPECTED_OUTPUT] - boot IMAGE in QEMU with no display, serial on stdout, and the isa-debug-exit
# device; the test passes if QEMU's exit status is EXPECTED_STATUS (and the serial output is EXPECTED_OUTPUT, if given).
# QEMU's exit status is (value written to port 0xf4 << 1) | 1, so the guest can report pass/fail.
img=${1:?usage: qemu-test.sh IMAGE EXPECTED_STATUS [EXPECTED_OUTPUT]}; want=${2:?}; text=$3
out=$(timeout 60 qemu-system-x86_64 -display none -serial stdio -no-reboot \
        -device isa-debug-exit,iobase=0xf4,iosize=0x04 -drive format=raw,file="$img",snapshot=on 2>/dev/null)
status=$?
out=${out//$'\r'/}
if [ "$status" != "$want" ]; then echo "FAIL: exit status $status, expected $want"; exit 1; fi
if [ -n "$text" ] && [ "$out" != "$text" ]; then echo "FAIL: output [$out], expected [$text]"; exit 1; fi
echo "PASS: status $status, output [$out]"
