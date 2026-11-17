"""run_qemu.py - helper shared by the Chapter 30 checks: build a .S file and run it on QEMU's RISC-V virt machine."""
import os, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
CH30 = os.path.join(HERE, "..", "..", "..", "chapters", "30-riscv")
def build(src, name=None, defsyms=(), ld="virt.ld", mattr="+m,+a", where=None):
    where = where or tempfile.mkdtemp()
    name = name or os.path.splitext(os.path.basename(src))[0]
    obj, elf = os.path.join(where, name + ".o"), os.path.join(where, name + ".elf")
    cmd = ["llvm-mc", "-filetype=obj", "-triple=riscv64", f"-mattr={mattr}", "-g", "-I", CH30, "-I", HERE]
    for d in defsyms: cmd += ["--defsym", d]
    subprocess.run(cmd + ["-o", obj, src], check=True)
    subprocess.run(["ld.lld", "-T", os.path.join(CH30, ld), "-o", elf, obj], check=True)
    return elf
def run(elf, text="", timeout=20, bios="none", delay=0.0):
    """Run on QEMU; text goes to the serial port. Returns (exit status, output). delay: seconds between lines."""
    import time
    p = subprocess.Popen(["qemu-system-riscv64", "-machine", "virt", "-bios", bios, "-kernel", elf, "-nographic",
                          "-serial", "stdio", "-monitor", "none", "-display", "none"],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    try:
        if delay:
            time.sleep(0.5)
            for line in text.splitlines(True):
                p.stdin.write(line.encode()); p.stdin.flush(); time.sleep(delay)
            out, _ = p.communicate(timeout=timeout)
        else:
            out, _ = p.communicate(text.encode(), timeout=timeout)
    except subprocess.TimeoutExpired:
        p.kill(); out, _ = p.communicate()
        return 124, out.decode(errors="replace")
    return p.returncode, out.decode(errors="replace")
