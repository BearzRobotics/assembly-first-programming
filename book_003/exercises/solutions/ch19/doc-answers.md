# Documentation exercise: the bus-master bit

Source: the Linux header `include/uapi/linux/pci_regs.h`, installed as `/usr/include/linux/pci_regs.h`:

    #define  PCI_COMMAND_MASTER	0x4	/* Enable bus mastering */

so bit 2 of the command register (offset 4 of the configuration space, low half). Experiment (chapter section 19.8, `g_edu.zig`): the EDU device's DMA round trip is *not* intact with the command register at `0x0103` and *is* intact at `0x0107`. `lspci -vv` prints the same bit as `BusMaster+` or `BusMaster-` in the `Control:` line.
