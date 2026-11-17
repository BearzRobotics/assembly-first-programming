"""tlrun.py - compile and run Tiny programs with the real toolchain (zc -> llvm-mc -> ld), for the tests and the solutions."""
import os
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
RT = os.path.join(HERE, "zig-out", "lib", "rt.o")


def zc_path(name="zc"):
    return os.path.join(HERE, "zig-out", "bin", name)


def compile_asm(src, flags=(), zc="zc"):
    """Run zc on source text; return (returncode, stdout, stderr)."""
    with tempfile.TemporaryDirectory() as d:
        f = os.path.join(d, "p.tl")
        open(f, "w").write(src)
        p = subprocess.run([zc_path(zc), *flags, f], capture_output=True, text=True, timeout=60)
        return p.returncode, p.stdout, p.stderr.replace(f, "p.tl")


def build(src, flags=(), zc="zc", keep=None):
    """Compile, assemble, link; return the path of the executable (in `keep` or a temporary directory the caller removes)."""
    d = keep or tempfile.mkdtemp(prefix="tl-")
    rc, asm, err = compile_asm(src, flags, zc)
    if rc != 0:
        raise RuntimeError(err)
    open(os.path.join(d, "p.s"), "w").write(asm)
    subprocess.run(["llvm-mc", "-filetype=obj", "-triple=x86_64-linux-gnu", os.path.join(d, "p.s"), "-o", os.path.join(d, "p.o")],
                   check=True, capture_output=True, timeout=60)
    subprocess.run(["ld", "-o", os.path.join(d, "p"), os.path.join(d, "p.o"), RT], check=True, capture_output=True, timeout=60)
    return os.path.join(d, "p")


def run(src, flags=(), zc="zc"):
    """Compile and run; return (exit status, stdout)."""
    import shutil
    exe = build(src, flags, zc)
    try:
        p = subprocess.run([exe], capture_output=True, text=True, timeout=30)
        return p.returncode, p.stdout
    finally:
        shutil.rmtree(os.path.dirname(exe), ignore_errors=True)
