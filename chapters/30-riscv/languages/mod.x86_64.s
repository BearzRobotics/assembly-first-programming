	.intel_syntax noprefix
	.file	"mod.c"
	.text
	.globl	modifier                        # -- Begin function modifier
	.p2align	4
	.type	modifier,@function
modifier:                               # @modifier
# %bb.0:
	push	rbp
	mov	rbp, rsp
	xor	ecx, ecx
	cmp	edi, 13
	setge	cl
	cmp	edi, 9
	mov	eax, -1
	cmovge	eax, ecx
	pop	rbp
	ret
.Lfunc_end0:
	.size	modifier, .Lfunc_end0-modifier
                                        # -- End function
	.globl	mul_add                         # -- Begin function mul_add
	.p2align	4
	.type	mul_add,@function
mul_add:                                # @mul_add
# %bb.0:
	push	rbp
	mov	rbp, rsp
	imul	rdi, rsi
	lea	rax, [rdi + rdx]
	pop	rbp
	ret
.Lfunc_end1:
	.size	mul_add, .Lfunc_end1-mul_add
                                        # -- End function
	.ident	"Ubuntu clang version 21.1.8 (6ubuntu1)"
	.section	".note.GNU-stack","",@progbits
	.addrsig
