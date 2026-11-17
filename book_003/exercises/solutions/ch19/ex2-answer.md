# Exercise 2: what may an ordinary process do?

`ioprobe` (chapter 19) makes four attempts. The predictions, and what happens as an ordinary user (uid not 0):

| attempt | prediction | result | why |
|---|---|---|---|
| `ioperm(0x3f8, 8, 1)` | refused | `EPERM` | changing the I/O permission bitmap needs `CAP_SYS_RAWIO` (`man 2 ioperm`) |
| `iopl(3)` | refused | `EPERM` | the same capability; `iopl` raises the privilege level for all ports (`man 2 iopl`) |
| `open("/dev/mem")` | refused | `EACCES` | the file is `root:kmem`, mode 0640: the permission check fails before the kernel's own restrictions (`CONFIG_STRICT_DEVMEM`) are reached |
| `open("/dev/port")` | refused | `EACCES` | the same, for the I/O port space |
| sysfs `config` of 0000:00:00.0 | allowed, but only the header | 64 bytes read of 256 requested | the kernel exposes only the standard header to unprivileged readers; the rest needs root |

As root the first four would succeed (given a kernel without lockdown); the check script skips these comparisons when it runs as root.
