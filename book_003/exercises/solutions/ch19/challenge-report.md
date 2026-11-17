# Independent challenge: three unknown devices

The machine is the chapter's guest `pci` started with `-device pvpanic-pci -device pci-serial -device ne2k_pci` (the reader is given only `challenge-args.txt` with the options *hidden*: it is told "three devices were added" and runs the scan).

The scan (QEMU 10.2.1, SeaBIOS):

| function | ids | class | BARs | what it is |
|---|---|---|---|---|
| 00:02.0 | 1b36:0011 | 0880 system peripheral | BAR0 memory 32-bit, 16 bytes | QEMU's pvpanic device (`-device pvpanic-pci`) |
| 00:03.0 | 1b36:0002 | 0700 serial controller | BAR0 I/O, 8 bytes | QEMU's PCI 16550A serial adapter (`-device pci-serial`) |
| 00:04.0 | 10ec:8029 | 0200 Ethernet controller | BAR0 I/O, 256 bytes | a Realtek RTL8029 (NE2000-compatible) network card (`-device ne2k_pci`) |

How each was identified: vendor `1b36` is Red Hat (QEMU's own devices), `10ec` is Realtek (`/usr/share/misc/pci.ids`); the device names come from `pci.ids` for these ids and from `qemu-system-x86_64 -device help`, whose `pci-serial`, `pvpanic-pci` and `ne2k_pci` entries are the only ones of this kind that fit the class codes and BAR shapes (an 8-byte I/O BAR is the footprint of a 16550 UART, 256 bytes of I/O the footprint of an NE2000).
