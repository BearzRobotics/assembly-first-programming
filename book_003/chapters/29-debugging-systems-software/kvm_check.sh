#!/bin/bash
# kvm_check.sh - how many exceptions does QEMU's own event log show when Chapter 18's kernel runs under KVM? (0: the CPU takes them itself.)
cd "$(dirname "$0")" || exit 2
if [ -w /dev/kvm ]; then QEMU_ACCEL=kvm ./qemu_events.sh pf | grep -c 'QEMU saw' || true; else echo "0 (no KVM here)"; fi
