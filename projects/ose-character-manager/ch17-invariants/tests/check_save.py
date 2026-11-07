# check_save.py - the SAVE side: error messages, "a failed save leaves the old file alone", no stray temporary
# files, and the order of the system calls (new file, fsync, rename) seen with strace.
# Usage: python3 -I tests/check_save.py          (run from the project directory)
import os, shutil, stat, subprocess, sys, tempfile

def run(commands, prefix=()):
    return subprocess.run(list(prefix) + ["./character"], input=commands, capture_output=True, text=True, timeout=20)

fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra))
    fail += 0 if ok else 1

with tempfile.TemporaryDirectory() as d:
    good = os.path.join(d, "party.ini")
    out = run(f"s\n{good}\nq\n").stdout
    check(f"Saved 4 characters to {good}." in out and os.path.exists(good), "saving the starting party")
    check(not os.path.exists(good + ".tmp"), "no .tmp file is left behind after a successful save")
    check(stat.S_IMODE(os.stat(good).st_mode) == 0o644, "the new file has mode 0644 (rw-r--r--)")
    first = open(good, "rb").read()

    out = run(f"s\n{d}/no/such/dir/x.ini\nq\n").stdout
    check(f"Could not save to {d}/no/such/dir/x.ini: No such file or directory.\n" in out, "saving into a directory that does not exist")

    long = "x" * 201
    out = run(f"s\n{long}\nq\n").stdout
    check("1 to 200 printable characters" in out, "a 201-character file name is refused")
    out = run("s\n\nq\n").stdout
    check("1 to 200 printable characters" in out, "an empty file name is refused")
    out = run("s\n").stdout
    check("Input ended; nothing changed." in out, "end of input at the file name prompt cancels")

    sub = os.path.join(d, "dirtarget"); os.mkdir(sub)
    out = run(f"s\n{sub}\nq\n").stdout
    check(f"Could not save to {sub}: Is a directory.\n" in out and not os.path.exists(sub + ".tmp"), "saving onto a directory fails, and the temporary file is removed")

    # a failed save must leave an existing file exactly as it was
    ro = os.path.join(d, "readonly"); os.mkdir(ro)
    target = os.path.join(ro, "keep.ini"); shutil.copy(good, target)
    os.chmod(ro, 0o555)
    try:
        out = run(f"r\nPip Underbough\ns\n{target}\nq\n").stdout
    finally:
        os.chmod(ro, 0o755)
    check(f"Could not save to {target}: Permission denied.\n" in out and open(target, "rb").read() == first, "a save that cannot create its temporary file leaves the old file unchanged")

    # overwriting an existing file replaces it completely
    out = run(f"r\nPip Underbough\ns\n{good}\nq\n").stdout
    second = open(good, "rb").read()
    check("Saved 3 characters" in out and second != first and b"Pip Underbough" not in second and second.count(b"[character]") == 3,
          "saving over an existing file replaces it completely")

    # the system calls, in order
    if shutil.which("strace"):
        log = os.path.join(d, "strace.log")
        target = os.path.join(d, "traced.ini")
        run(f"s\n{target}\nq\n", prefix=["strace", "-o", log, "-e", "trace=openat,open,write,fsync,close,rename,unlink"])
        seq = [l for l in open(log).read().splitlines()
               if (("traced.ini.tmp" in l and (l.startswith("open") or l.startswith("openat"))) or l.startswith("fsync") or l.startswith("rename"))]
        kinds = ["open" if l.startswith("open") else "fsync" if l.startswith("fsync") else "rename" for l in seq]
        check(kinds == ["open", "fsync", "rename"], "strace shows: create traced.ini.tmp, fsync, rename (in that order)", "\n".join(seq))
    else:
        print("skip  strace is not installed")
sys.exit(1 if fail else 0)
