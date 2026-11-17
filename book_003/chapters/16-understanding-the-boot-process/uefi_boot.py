#!/usr/bin/env python3
"""uefi_boot.py PROGRAM.efi - boot a UEFI application under QEMU with the OVMF firmware and print the firmware's console.

The program is copied to  EFI/BOOT/BOOTX64.EFI  of a temporary directory, which QEMU shows to the guest as a FAT disk
(-drive file=fat:rw:DIR: no mkfs, no mount). That path is the "removable media" fallback every UEFI firmware searches when no
boot entry is configured. OVMF's code and a private copy of its variable store are two pflash drives; the console is the serial port."""
import os, re, shutil, subprocess, sys, tempfile

CODE = "/usr/share/OVMF/OVMF_CODE_4M.fd"
VARS = "/usr/share/OVMF/OVMF_VARS_4M.fd"


def run(efi, timeout=90):
    with tempfile.TemporaryDirectory(prefix="uefi") as tmp:
        boot = os.path.join(tmp, "esp", "EFI", "BOOT")
        os.makedirs(boot)
        shutil.copy(efi, os.path.join(boot, "BOOTX64.EFI"))
        shutil.copy(VARS, os.path.join(tmp, "vars.fd"))
        cmd = ["qemu-system-x86_64", "-machine", "q35", "-accel", "tcg", "-m", "256",
               "-drive", f"if=pflash,format=raw,readonly=on,file={CODE}",
               "-drive", f"if=pflash,format=raw,file={os.path.join(tmp, 'vars.fd')}",
               "-drive", f"file=fat:rw:{os.path.join(tmp, 'esp')},format=raw",
               "-display", "none", "-serial", "stdio", "-net", "none", "-no-reboot"]
        for attempt in (1, 2):                      # a start-up stall of QEMU on a loaded machine prints nothing: try once more
            p = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout)
            text = re.sub(r"\x1b\[[0-9;?=]*[A-Za-z]", "", p.stdout.decode("utf-8", "replace")).replace("\r\n", "\n").replace("\r", "")
            if text.strip():
                break
        return text


if __name__ == "__main__":
    sys.stdout.write(run(sys.argv[1]))
