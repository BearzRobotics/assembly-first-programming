# character.inc - the character record for the OSE character manager.
# Include after io.inc:  .include "character.inc"
#
# struc defines a name for each field's OFFSET (character.xp, character.level, ...) and the total
# size (character_size). Nothing is allocated here: it is only a description of the layout.
# Use a record through a pointer:   mov al, [rdi + character.level]
#
# Layout (offset: field, size). The order is deliberate: largest fields first, so no padding is needed
# between fields; only the end is padded, so that records in an array stay 4-byte aligned.
#    0: xp        4 bytes (unsigned)
#    4: hp_max    2 bytes
#    6: hp_cur    2 bytes
#    8: name_len  1 byte      the name is length-prefixed: name_len, then name, adjacent
#    9: name      32 bytes
#   41: class_id  1 byte      index into class_names
#   42: level     1 byte
#   43: scores    6 bytes     STR INT WIS DEX CON CHA
#   49: (3 bytes of padding)
#   52: end  (character_size)

.intel_syntax noprefix

.equ NAME_MAX, 32
.equ ABILITY_COUNT, 6

# layout of character: each field is a constant holding its byte offset
.equ character.xp, 0
.equ character.hp_max, character.xp + 4
.equ character.hp_cur, character.hp_max + 2
.equ character.name_len, character.hp_cur + 2
.equ character.name, character.name_len + 1
.equ character.class_id, character.name + NAME_MAX
.equ character.level, character.class_id + 1
.equ character.scores, character.level + 1
               # size rounded up to a multiple of 4
.equ character_size, ((character.scores + ABILITY_COUNT) + 3) & ~3
