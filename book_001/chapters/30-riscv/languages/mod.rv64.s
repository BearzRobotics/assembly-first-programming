	.attribute	4, 16
	.attribute	5, "rv64i2p1_m2p0_zmmul1p0"
	.file	"mod.c"
	.text
	.globl	modifier                        # -- Begin function modifier
	.p2align	2
	.type	modifier,@function
modifier:                               # @modifier
# %bb.0:
	slti	a1, a0, 9
	slti	a0, a0, 13
	xori	a0, a0, 1
	neg	a1, a1
	or	a0, a1, a0
	ret
.Lfunc_end0:
	.size	modifier, .Lfunc_end0-modifier
                                        # -- End function
	.globl	mul_add                         # -- Begin function mul_add
	.p2align	2
	.type	mul_add,@function
mul_add:                                # @mul_add
# %bb.0:
	mul	a0, a1, a0
	add	a0, a0, a2
	ret
.Lfunc_end1:
	.size	mul_add, .Lfunc_end1-mul_add
                                        # -- End function
	.ident	"Ubuntu clang version 21.1.8 (6ubuntu1)"
	.section	".note.GNU-stack","",@progbits
	.addrsig
