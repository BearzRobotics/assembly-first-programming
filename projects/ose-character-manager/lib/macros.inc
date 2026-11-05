; macros.inc - the text macros used by the OSE character manager.
; Included with:  %include "macros.inc"
; Macros are TEXT SUBSTITUTION done by the assembler, so they live in a file that every program includes.
; (The functions they call must be visible to the including file: either defined in it, or declared with
; `extern`, as in the linked program of Chapter 19.)
;
; ---- text macros --------------------------------------------------------------------------
; defstr NAME, "text", 10   defines NAME (the bytes) and NAME_len (their count)
; CAUTION: NAME must not be a register or instruction name (sp, ax, si, int, str, ...). NASM then reports a
; confusing error such as "label, instruction or prefix expected at start of line, found `sp'".
%macro defstr 2+
%1:     db %2
%1_len: equ $ - %1
%endmacro

; say NAME   prints a string defined with defstr
%macro say 1
    mov   rdi, %1
    mov   esi, %1_len
    call  write_buf
%endmacro
