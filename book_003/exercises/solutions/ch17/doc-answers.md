# Documentation exercises

**1. IA-32e initialization (Intel SDM Vol. 3, section 12.8.5, PDF page 3531 of the cached edition).** The five steps, in order:
(1) disable paging (`CR0.PG = 0`); (2) enable PAE (`CR4.PAE = 1`); (3) load `CR3` with the PML4's physical address; (4) set
`IA32_EFER.LME = 1`; (5) enable paging (`CR0.PG = 1`). `entry.s` does 2, 3, 4, 5 in that order; step 1 is missing because the
processor starts the stub with paging off. The manual adds two requirements the code honours: the `mov cr0` that enables paging and
the instructions after it must be in an identity-mapped page (the tables identity-map the first 1 GiB, and the code is at 0x7E00),
and the PML4 must be in the first 4 GiB (it is at 0x1000). `check_ch17.py` extracts the page with `pdftotext` and checks the order.

**2. `GetMemoryMap()` (UEFI specification 2.11, section 7.2.3 / PDF page 244; `ExitBootServices()`, PDF page 288).** The returned `MapKey` identifies the *current* memory map.
`ExitBootServices(ImageHandle, MapKey)` fails with `EFI_INVALID_PARAMETER` if the map changed since the key was obtained (any
allocation, even printing, can change it), so a UEFI loader must call `GetMemoryMap`, then `ExitBootServices` immediately, and retry
the pair if the second call fails. The specification says so in these words: "On success a MapKey is returned that identifies the current memory map. The firmware's key
is changed every time something in the memory map changes" and "If MapKey value is incorrect, ExitBootServices() returns
EFI_INVALID_PARAMETER and GetMemoryMap() with ExitBootServices() must be called again" (`check_ch17.py` finds both sentences in the
cached PDF). Not run: this chapter's UEFI example exits through `ResetSystem`, not `ExitBootServices`, so the behaviour comes from the
specification, not from an experiment.
