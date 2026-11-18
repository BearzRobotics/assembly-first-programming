# abi_audit_lib.asm - every function of the OSE library in ONE shared object, so check_abi.py can call each of them
# through the abi_check tool of Chapter 25. This file is used only by the audit; the program does not use it.
.intel_syntax noprefix

.globl strlen, write_buf, write_z, write_p, write_num, write_num_pad, read_line, parse_uint
.globl rng_seed_system, rng_seed, rng_next32, rng_uniform, roll_dice
.globl mem_alloc, mem_free, mem_usable, mem_resize
.globl vec_init, vec_free, vec_push, vec_get, vec_pop, vec_remove, vec_insert
.globl hash_fnv1a, hash_fnv1a_fold, hmap_init, hmap_free, hmap_clear, hmap_reserve, hmap_insert, hmap_shift   # (Chapter 17)
.globl file_open, file_close, write_all, read_all, file_load, file_save, errno_name, write_err_z, write_err_num

.include "io.inc"
.include "random.inc"
.include "heap.inc"
.include "vec.inc"
.include "file.inc"
.include "hash.inc"

# A control for the audit: a function that breaks the convention on purpose. The audit must report it.
.globl deliberately_bad
deliberately_bad:
    mov   rbx, 1                    # rbx is callee-saved: this is the bug
    ret
