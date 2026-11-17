#!/bin/sh
# Encodings of instructions that systems code needs, from llvm-mc (Intel syntax, x86-64): "instruction | bytes".
while IFS= read -r i; do
  b=$(echo "$i" | llvm-mc -triple=x86_64-linux-gnu -x86-asm-syntax=intel -show-encoding 2>&1 | sed -n 's/.*# encoding: \[\(.*\)\]$/\1/p' | sed 's/0x//g; s/,/ /g')
  printf '%-14s | %s\n' "$i" "$b"
done <<'EOF'
syscall
sysretq
cli
sti
hlt
iretq
cpuid
rdmsr
wrmsr
lgdt [rax]
lidt [rax]
ltr ax
swapgs
out dx, al
in al, dx
mov cr3, rax
invlpg [rax]
lfence
mfence
pause
int3
ud2
EOF
