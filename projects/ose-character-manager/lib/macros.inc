# macros.inc - the text macros used by the OSE character manager.
# Included with:  .include "macros.inc"
# Macros are TEXT SUBSTITUTION done by the assembler, so they live in a file that every program includes.
# (The functions they call must be visible to the including file: either defined in it, or declared with
# `extern`, as in the linked program of Chapter 24.)
#
# ---- text macros --------------------------------------------------------------------------
# defstr NAME, "text", 10   defines NAME (the bytes) and NAME_len (their count)
# CAUTION: NAME must not be a register or instruction name (sp, ax, si, int, str, ...). The assembler then reports a
# confusing error such as "label, instruction or prefix expected at start of line, found `sp'".
.intel_syntax noprefix

.macro defstr name, text:vararg
\name: .ascii \text
.equ \name\()_len, . - \name
.endm

# say NAME   prints a string defined with defstr
.macro say name
    mov   rdi, offset \name
    mov   esi, offset \name\()_len
    call  write_buf
.endm
