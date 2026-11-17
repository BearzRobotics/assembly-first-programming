# check_files.py - countfile and copyfile against wc and cmp, and their error paths.
import os, subprocess, sys, tempfile
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1
sizes = [0, 1, 15, 16, 17, 31, 32, 33, 4095, 4096, 4097, 8192, 100000]
with tempfile.TemporaryDirectory() as d:
    bad = 0
    for n in sizes:
        data = os.urandom(n)
        src, dst = os.path.join(d, "s"), os.path.join(d, "d")
        open(src, "wb").write(data)
        out = subprocess.run(["./countfile", src], capture_output=True, text=True).stdout.strip()
        wc = subprocess.run(["wc", "-c", "-l", src], capture_output=True, text=True).stdout.split()
        want = f"{wc[1]} bytes, {wc[0]} lines"
        rc = subprocess.run(["./copyfile", src, dst]).returncode
        same = os.path.exists(dst) and open(dst, "rb").read() == data
        if out != want or rc != 0 or not same:
            bad += 1; print("   size", n, repr(out), "want", repr(want), "copy rc", rc, "identical", same)
    check(bad == 0, f"countfile equals wc and copyfile equals the original for {len(sizes)} sizes around the buffer sizes")

    # a pipe delivers its data in pieces: read returns 3, then 4, then 0
    p = subprocess.Popen(["strace", "-e", "trace=read", "-o", os.path.join(d, "st"), "./countfile", "/dev/stdin"],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    import time
    p.stdin.write("abc"); p.stdin.flush(); time.sleep(0.3); p.stdin.write("def\n"); p.stdin.close()
    out = p.stdout.read().strip(); p.wait()
    reads = [l for l in open(os.path.join(d, "st")).read().splitlines() if l.startswith("read(3")]
    check(out == "7 bytes, 1 lines" and len(reads) == 3 and reads[0].endswith("= 3") and reads[1].endswith("= 4") and reads[2].endswith("= 0"),
          "a pipe: read returns 3 bytes, then 4, then 0, and the count is still right", "\n".join(reads))

    r = subprocess.run(["./countfile", os.path.join(d, "nope")], capture_output=True, text=True)
    check(r.returncode == 1 and "No such file or directory" in r.stderr and r.stdout == "", "countfile: a missing file goes to stderr, status 1")
    r = subprocess.run(["./countfile", d], capture_output=True, text=True)
    check(r.returncode == 1 and "Is a directory" in r.stderr, "countfile: a directory cannot be read")
    r = subprocess.run(["./countfile"], capture_output=True, text=True)
    check(r.returncode == 2 and "usage" in r.stderr, "countfile: no argument gives the usage message, status 2")
    src = os.path.join(d, "s"); open(src, "w").write("x\n")
    r = subprocess.run(["./copyfile", os.path.join(d, "nope"), os.path.join(d, "o")], capture_output=True, text=True)
    check(r.returncode == 1 and "cannot open" in r.stderr, "copyfile: missing source")
    r = subprocess.run(["./copyfile", src, os.path.join(d, "no", "dir", "o")], capture_output=True, text=True)
    check(r.returncode == 1 and "cannot create" in r.stderr and "No such file" in r.stderr, "copyfile: destination in a missing directory")
    r = subprocess.run(["./copyfile", src, "/dev/full"], capture_output=True, text=True)
    check(r.returncode == 1 and "No space left on device" in r.stderr, "copyfile: a full device is reported (/dev/full)")
    r = subprocess.run(["./copyfile", src], capture_output=True, text=True)
    check(r.returncode == 2 and "usage" in r.stderr, "copyfile: wrong argument count gives the usage message, status 2")
sys.exit(1 if fail else 0)
