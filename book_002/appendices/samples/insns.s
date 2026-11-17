mov rax, rbx
mov eax, 1
mov rax, [rbx+rcx*8+16]
movzx eax, byte ptr [rdi]
movsxd rax, edi
lea rax, [rdi+rdi*4]
add rax, 8
sub rsp, 24
imul rax, rdx
cdq
cqo
idiv rcx
xor eax, eax
test rdi, rdi
cmp edi, 5
shl rax, 3
sar rax, 63
call rax
ret
jmp qword ptr [rdi*8+0x402020]
cmovs eax, edi
sete al
push rbp
pop rbp
leave
syscall
int3
nop
rep movsb
endbr64
