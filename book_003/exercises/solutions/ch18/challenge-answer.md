# Independent challenge — the keyboard

`challenge_keys.zig` unmasks only IRQ 1 (`pic.init(0xFD, 0xFF)`: bit 1 clear), registers `onKey` at vector 33 (`pic.first_vector + 1`),
reads port `0x60`, prints the scancode and sends the EOI. `keys.py` starts the machine with a monitor on a TCP port, waits for the line
`keys: ready`, sends `sendkey a`, and gets `keys: scancode 0x1e` (the key `a` pressed: scancode set 1) and `keys: scancode 0x9e`
(released: the same code with bit 7 set). The kernel exits with 0x10 after two codes.
Two details that matter: the handler must read port `0x60` (the controller does not send another byte until it is read), and it must
send the EOI (without it the second interrupt never arrives).
