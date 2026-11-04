; layout.asm - records with NASM's struc/endstruc, and what alignment does to their size.
; Prints the offset and size of every field, computed by the ASSEMBLER from the declarations.
; Build: make    Run: ./layout
default rel
global _start
%include "io.inc"

; A record whose fields are listed in a careless order: small, big, small, big.
struc careless
    .a: resb 1
        alignb 4                    ; a 4-byte field must start at a multiple of 4: skip to the next one
    .b: resd 1
    .c: resb 1
        alignb 4
    .d: resd 1
endstruc                            ; defines careless_size

; The same four fields, biggest first: no gaps inside.
struc tidy
    .b: resd 1
    .d: resd 1
    .a: resb 1
    .c: resb 1
        alignb 4                    ; round the total size up so that arrays of records stay aligned
endstruc

; The character record used by the OSE manager (the order is deliberate, see the chapter).
struc character
    .xp:       resd 1               ; experience points
    .hp_max:   resw 1               ; hit points, maximum
    .hp_cur:   resw 1               ; hit points, current
    .name_len: resb 1               ; length-prefixed name: the length byte ...
    .name:     resb 32              ; ... immediately followed by up to 32 characters
    .class_id: resb 1               ; index into a table of class names
    .level:    resb 1
    .scores:   resb 6               ; STR INT WIS DEX CON CHA
               alignb 4
endstruc

section .data
defstr h1,    "careless", 10
defstr h2,    "tidy", 10
defstr h3,    "character", 10
defstr f_a,       "  a         offset "
defstr f_b,       "  b         offset "
defstr f_c,       "  c         offset "
defstr f_d,       "  d         offset "
defstr f_xp,      "  xp        offset "
defstr f_hpmax,   "  hp_max    offset "
defstr f_hpcur,   "  hp_cur    offset "
defstr f_namelen, "  name_len  offset "
defstr f_name,    "  name      offset "
defstr f_class,   "  class_id  offset "
defstr f_level,   "  level     offset "
defstr f_scores,  "  scores    offset "
defstr f_size,    "  SIZE            = "
defstr nl,        10

section .text

; field(rdi = label, rsi = label length, edx = offset): print "<label><offset>\n"
field:
    push  rbx
    mov   ebx, edx                  ; keep the offset: write_buf will clobber edx
    call  write_buf
    mov   edi, ebx
    mov   esi, 2
    call  write_num_pad
    say   nl
    pop   rbx
    ret

%macro show 2                       ; show LABEL, VALUE
    mov   rdi, %1
    mov   esi, %1_len
    mov   edx, %2
    call  field
%endmacro

_start:
    say   h1
    show  f_a, careless.a
    show  f_b, careless.b
    show  f_c, careless.c
    show  f_d, careless.d
    show  f_size, careless_size
    say   h2
    show  f_b, tidy.b
    show  f_d, tidy.d
    show  f_a, tidy.a
    show  f_c, tidy.c
    show  f_size, tidy_size
    say   h3
    show  f_xp, character.xp
    show  f_hpmax, character.hp_max
    show  f_hpcur, character.hp_cur
    show  f_namelen, character.name_len
    show  f_name, character.name
    show  f_class, character.class_id
    show  f_level, character.level
    show  f_scores, character.scores
    show  f_size, character_size
    mov   eax, 60
    xor   edi, edi
    syscall
