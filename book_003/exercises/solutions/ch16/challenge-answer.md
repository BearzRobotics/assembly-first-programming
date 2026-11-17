# Independent challenge — the mystery image

`diskinfo out/mystery.img` (and `xxd`) show: a valid `55 AA` signature; one MBR entry of type `0xEE` (protective); a GPT header with
two partitions, `ESP` (type c12a7328-f81f-11d2-ba4b-00a0c93ec93b, the EFI System Partition) and `root` (a Linux filesystem). Booted by a
BIOS (`qemu_lab.py boot out/mystery.img`) it prints `hello from the boot sector`: the first **440 bytes** (the code area of the MBR,
before the 4-byte disk signature at offset 440) hold real code. So the image is bootable **both ways**: a BIOS runs the code in
sector 0, and a UEFI firmware ignores it and reads the GPT. That is exactly how BIOS-booting from a GPT disk works in practice: the
protective MBR is a legal place for boot code (a boot loader's first stage lives there).
