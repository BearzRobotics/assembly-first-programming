#!/usr/bin/env python3
"""Encode x86-64 system descriptors by hand: flat GDT segments and an IDT interrupt gate, with the field positions of the
Intel SDM (Volume 3, chapters 3 and 6)."""
import struct
def gdt(base, limit, access, flags):
    lo = (limit & 0xFFFF) | ((base & 0xFFFFFF) << 16) | (access << 40) | (((limit >> 16) & 0xF) << 48) | (flags << 52) | ((base >> 24) << 56)
    return lo
print("null        %016x" % 0)
print("code64 ring0 %016x   access 0x9a (P, DPL0, S, code, R), flags 0xa (G, L)" % gdt(0, 0xFFFFF, 0x9A, 0xA))
print("data   ring0 %016x   access 0x92 (P, DPL0, S, data, W), flags 0xc (G, D/B)" % gdt(0, 0xFFFFF, 0x92, 0xC))
print("code64 ring3 %016x   access 0xfa (DPL3)" % gdt(0, 0xFFFFF, 0xFA, 0xA))
def gate(offset, selector, typ, dpl=0, ist=0):
    lo = (offset & 0xFFFF) | (selector << 16) | (ist << 32) | ((typ | (dpl << 5) | 0x80) << 40) | (((offset >> 16) & 0xFFFF) << 48)
    hi = offset >> 32
    return lo, hi
lo, hi = gate(0xFFFFFFFF80001234, 0x08, 0x0E)
print("interrupt gate (handler 0xffffffff80001234, selector 0x08, type 0xe): %016x %016x" % (lo, hi))
print("bytes:", struct.pack("<QQ", lo, hi).hex(" "))
print("trap gate type is 0xf; the IDT has 256 entries of 16 bytes = %d bytes; lidt limit = %d" % (256 * 16, 256 * 16 - 1))
