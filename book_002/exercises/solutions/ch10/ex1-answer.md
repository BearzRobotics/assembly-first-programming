# Chapter 10, exercise 1 - the input buffer

`main` (`0x4013f7`) reserves `sub rsp,0x88` bytes (136) and sets `rbp = rsp` (`mov rbp,rsp`). The `fgets` call is

```text
  mov  rdx,QWORD PTR [rip+0x2c11]   # stdin   -> third argument: the stream
  mov  esi,0x80                     # 128     -> second argument: the size
  mov  rdi,rbp                      # rsp     -> first argument: the destination
  call fgets@plt
```

So the buffer is **128 bytes at the bottom of the frame** (`rsp .. rsp + 0x7f`), and `fgets` stores **at most 127 characters plus the terminating zero** (its documented behaviour: `man 3 fgets`). The frame is 136, not 128, because the extra 8 bytes keep the stack 16-byte aligned for the calls that follow (the return address and two saved registers account for 24 more bytes, and 24 + 136 = 160 is a multiple of 16). The size 128 does not come from the frame size at all: it comes from the **argument** of the one call that fills the buffer, which is the evidence to trust. `check_ch10.py` finds the `mov esi,0x80` and the `sub rsp,0x88` in the real disassembly.
