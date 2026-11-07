# layout.asm - records laid out with named field offsets, and what alignment does to their size.
# Prints the offset and size of every field, computed by the ASSEMBLER from the declarations.
# Build: make    Run: ./layout
.intel_syntax noprefix

.globl _start
.include "io.inc"

# A record whose fields are listed in a careless order: small, big, small, big.
# layout of careless: each field is a constant holding its byte offset
.equ careless.a, 0
        # size rounded up to a multiple of 4 # a 4-byte field must start at a multiple of 4: skip to the next one
.equ careless.b, ((careless.a + 1) + 3) & ~3
.equ careless.c, careless.b + 4
        # size rounded up to a multiple of 4
.equ careless.d, ((careless.c + 1) + 3) & ~3
.equ careless_size, careless.d + 4  # defines careless_size

# The same four fields, biggest first: no gaps inside.
# layout of tidy: each field is a constant holding its byte offset
.equ tidy.b, 0
.equ tidy.d, tidy.b + 4
.equ tidy.a, tidy.d + 4
.equ tidy.c, tidy.a + 1
        # size rounded up to a multiple of 4 # round the total size up so that arrays of records stay aligned
.equ tidy_size, ((tidy.c + 1) + 3) & ~3

# The character record used by the OSE manager (the order is deliberate, see the chapter).
# layout of character: each field is a constant holding its byte offset
.equ character.xp, 0                # experience points
.equ character.hp_max, character.xp + 4 # hit points, maximum
.equ character.hp_cur, character.hp_max + 2 # hit points, current
.equ character.name_len, character.hp_cur + 2 # length-prefixed name: the length byte ...
.equ character.name, character.name_len + 1 # ... immediately followed by up to 32 characters
.equ character.class_id, character.name + 32 # index into a table of class names
.equ character.level, character.class_id + 1
.equ character.scores, character.level + 1 # STR INT WIS DEX CON CHA
               # size rounded up to a multiple of 4
.equ character_size, ((character.scores + 6) + 3) & ~3

.data
defstr h1, "careless\n"
defstr h2, "tidy\n"
defstr h3, "character\n"
defstr f_a, "  a         offset "
defstr f_b, "  b         offset "
defstr f_c, "  c         offset "
defstr f_d, "  d         offset "
defstr f_xp, "  xp        offset "
defstr f_hpmax, "  hp_max    offset "
defstr f_hpcur, "  hp_cur    offset "
defstr f_namelen, "  name_len  offset "
defstr f_name, "  name      offset "
defstr f_class, "  class_id  offset "
defstr f_level, "  level     offset "
defstr f_scores, "  scores    offset "
defstr f_size, "  SIZE            = "
defstr nl, "\n"

.text

# field(rdi = label, rsi = label length, edx = offset): print "<label><offset>\n"
field:
    push  rbx
    mov   ebx, edx                  # keep the offset: write_buf will clobber edx
    call  write_buf
    mov   edi, ebx
    mov   esi, 2
    call  write_num_pad
    say   nl
    pop   rbx
    ret

.macro show label, value   # show LABEL, VALUE
    mov   rdi, offset \label
    mov   esi, offset \label\()_len
    mov   edx, \value
    call  field
.endm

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
