; character.inc - the character record for the OSE character manager.
; Include after io.inc:  %include "character.inc"
;
; struc defines a name for each field's OFFSET (character.xp, character.level, ...) and the total
; size (character_size). Nothing is allocated here: it is only a description of the layout.
; Use a record through a pointer:   mov al, [rdi + character.level]
;
; Layout (offset: field, size). The order is deliberate: largest fields first, so no padding is needed
; between fields; only the end is padded, so that records in an array stay 4-byte aligned.
;    0: xp        4 bytes (unsigned)
;    4: hp_max    2 bytes
;    6: hp_cur    2 bytes
;    8: name_len  1 byte      the name is length-prefixed: name_len, then name, adjacent
;    9: name      32 bytes
;   41: class_id  1 byte      index into class_names
;   42: level     1 byte
;   43: scores    6 bytes     STR INT WIS DEX CON CHA
;   49: (3 bytes of padding)
;   52: end  (character_size)

NAME_MAX      equ 32
ABILITY_COUNT equ 6

struc character
    .xp:       resd 1
    .hp_max:   resw 1
    .hp_cur:   resw 1
    .name_len: resb 1
    .name:     resb NAME_MAX
    .class_id: resb 1
    .level:    resb 1
    .scores:   resb ABILITY_COUNT
               alignb 4
endstruc
