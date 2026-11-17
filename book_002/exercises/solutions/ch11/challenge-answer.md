# Chapter 11, independent challenge - `inventory`

Three structures, recovered from the stripped `out/inventory` (functions at `0x401150`, `0x4011a0`, `0x40122b`):

```c
struct sample {            /* sample_sum, 0x401150: a loop over 16-byte elements */
    uint64_t t;            /* +0   8   (never read by sample_sum; main stores 100, 200, 300 here) */
    int16_t  v[3];         /* +8   3 x 2: three signed words read at +8, +0xa, +0xc (movsx WORD) and added */
    uint8_t  ok;           /* +14  1   tested first (cmp BYTE PTR [..+0xe], 0): only rows with ok != 0 are summed */
                           /* +15  padding; sizeof == 16 (the loop's stride is 0x10) */
};

struct chunk {             /* chunk_append, 0x4011a0: walks [c+0] until null, calloc(1, 0x28) */
    struct chunk *next;    /* +0   8   the chain pointer; the walk is  c = [c]  until it is 0 */
    uint32_t used;         /* +8   4   incremented by n after memcpy */
    uint8_t  data[28];     /* +12  28  memcpy target at c+12+used; the limit tested is 0x1c = 28 */
};                         /* sizeof == 40 = 0x28, the size given to calloc */

struct cmd {               /* cmd_cost, 0x40122b: a switch on the byte at +0 against 'R' (0x52), 'W' (0x57), 'D' (0x44) */
    uint8_t op;            /* +0   1   the tag */
    union {                /* +4   (4-byte aligned: the arms start with a 4-byte field) */
        struct { uint32_t addr; uint16_t len; } read;    /* 'R': len at +8, a word */
        struct { uint32_t addr; uint32_t val; } write;   /* 'W': val at +8, a dword, tested against zero */
        struct { uint16_t ms; } wait;                    /* 'D': ms at +4, a word */
    } a;
};                         /* sizeof == 12 (op, 3 bytes of padding, an 8-byte union) */
```

What they might be: a sensor reading with a validity flag, a chain of fixed-size buffer chunks (append fills the last one and links a fresh one when the data does not fit), and a tagged command (read, write, wait) with a cost for each. `check_ch11.py` compares the offsets above with `ptype /o` of the symbol build and checks the numbers it can find in the stripped code (the `calloc` size, the 28-byte limit, the tag characters).
