# Chapter 2, exercise 5: a disposable disk

Writing 8 KiB at offset 4096 through the overlay (`qemu-io -c 'write -P 0xAA 4096 8192' overlay.qcow2`) leaves `base.img` with the same SHA-256, because the writes go to the overlay.

The overlay file is far larger than the data written (196,616 bytes for 4 KiB on this machine's QEMU 10.2.1) because a qcow2 file is not a flat copy of the data: it holds its own header, tables that map the virtual disk's clusters to the file, and reference counts, and it allocates data in **clusters** (64 KiB by default), so even a 4 KiB write takes a whole cluster. `check_ch02.py` runs the 8 KiB version and checks that the base is unchanged and the overlay is larger than 8 KiB.
