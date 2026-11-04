# Appendix A — Linux and WSL Setup, Troubleshooting, and Tested Versions

Chapter 2 §2.1 has the short version. This appendix adds details and a troubleshooting list. Windows-side steps follow **Microsoft's official documentation**, linked throughout; the Linux-side steps were run on the toolchain listed in §A.4.

## A.1 What you need

| Requirement | Details |
|---|---|
| Processor | x86-64 (Intel or AMD). Check with `uname -m` (prints `x86_64`). ARM computers (`aarch64`/`arm64`) cannot run these programs natively. |
| Operating system | Linux, or Windows 10 version 2004 (build 19041) or later / Windows 11 with WSL. |
| Disk | A few hundred MB for the tools. |
| Terminal | Any Linux terminal; on Windows, Windows Terminal or the Ubuntu app. |

## A.2 Windows: install and check WSL

Official reference: [Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install).

1. Open PowerShell or Command Prompt **as administrator**.
2. `wsl --install`, then restart. By default this installs Ubuntu. On first launch it asks for a Linux username and password.
3. To see other distributions: `wsl --list --online`. To install a specific one: `wsl --install -d <DistroName>`. The book is tested on Ubuntu; other distributions work if you can install the same tools, but package names and versions may differ.
4. Verify the version: `wsl -l -v` (or `wsl --list --verbose`). The `VERSION` column should be `2`. If it says `1`, run `wsl --set-default-version 2` for future installs; see Microsoft's [Basic commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands) and [Compare WSL versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions) for converting an existing distribution.
5. Keep WSL current: `wsl --update`. To restart every WSL instance: `wsl --shutdown`.

### Where to keep your files

Microsoft's guidance ([Working across file systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems)): for the best performance, store files in the WSL (Linux) file system when you work with Linux tools. So create your project under your Linux home directory (`~`), not `/mnt/c/...`.

```console
$ mkdir -p ~/asm-book && cd ~/asm-book
```

To open the current Linux folder in Windows File Explorer, run `explorer.exe .` (note the final period). The same files are visible from Windows at `\\wsl$`.

### Editors

Any editor works inside Linux (`nano`, `vim`). For Visual Studio Code on Windows, install its WSL support: [Developing in WSL](https://code.visualstudio.com/docs/remote/wsl).

## A.3 Install the tools

```console
$ sudo apt update
$ sudo apt install nasm make binutils gdb gcc
```

Later chapters add `clang` (Chapter 20) and `qemu-system-x86` (Part V). To build the book as a PDF (`make pdf`) you also need Google Chrome or Chromium, `poppler-utils` (for `pdftotext`), and the Python packages `markdown-it-py` and `pygments` (Ubuntu: `sudo apt install poppler-utils python3-markdown-it python3-pygments`). Install them when you need them. From the repository root, `make check-tools` reports what is present.

## A.4 Tested versions

The book's examples and every captured output were produced on:

| Component | Version |
|---|---|
| OS | Ubuntu 26.04.1 LTS, under WSL 2 (kernel `6.18.54.1-microsoft-standard-WSL2`) |
| NASM | 3.01 |
| GNU binutils (`ld`, `objdump`, `readelf`) | 2.46 |
| GDB | 17.1 |
| GCC | 15.2.0 |
| Clang | 21.1.8 |
| GNU Make | 4.4.1 |
| QEMU | 10.2.1 |

Differences with other versions are usually cosmetic: disassembly formatting, warning text, or GDB message wording. One specific note: NASM 3.x warns about plain `[label]` memory operands unless `default rel` is set, which is why the examples begin with that line (Chapter 3).

## A.5 Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `wsl --install` shows help text instead of installing | WSL is already installed. Run `wsl --list --online`, then `wsl --install -d <DistroName>` (Microsoft, [Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install)). |
| The install hangs at 0.0% | Download first: `wsl --install --web-download -d <DistroName>` (same page). |
| Errors about virtualization | Virtualization must be enabled in the computer's BIOS/UEFI settings, and the *Virtual Machine Platform* Windows feature must be on. The BIOS menu differs per computer. See Microsoft's [Troubleshooting WSL](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting). |
| `E: Unable to locate package nasm` | Run `sudo apt update` first. |
| `nasm: command not found` after installing | Close and reopen the terminal; check with `command -v nasm`. |
| `uname -m` prints `aarch64` | Your processor is ARM. Use an x86-64 machine or an x86-64 Linux VM. |
| Builds are very slow | You may be working under `/mnt/c`. Move the project into your Linux home directory (§A.2). |
| `ld: cannot find ...` or `Permission denied` running `./hello` | Check you are in the right directory (`pwd`, `ls`), and that `make` finished without errors. |

If something here does not match what you see, read the exact error message first. Chapter 17 and Chapter 18 teach you how to investigate from there.

## A.6 Sources

- Microsoft Learn, WSL: [Install](https://learn.microsoft.com/en-us/windows/wsl/install), [Basic commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands), [Set up a development environment](https://learn.microsoft.com/en-us/windows/wsl/setup/environment), [File systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems), [Troubleshooting](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting), [Compare versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions)
- Visual Studio Code: [Developing in WSL](https://code.visualstudio.com/docs/remote/wsl)
