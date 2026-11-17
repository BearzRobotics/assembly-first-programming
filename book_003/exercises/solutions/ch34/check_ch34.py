#!/usr/bin/env python3
"""check_ch34.py - re-derives every answer of Chapter 34 (Project 4, a restricted executable loader) from the reference loader.

Run from anywhere:  python3 -I book_003/exercises/solutions/ch34/check_ch34.py   (the chapter must be built: `make -C book_003/chapters/34-*`)
Every ```values block of an answer file is compared with what this script measures."""
import glob, os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = glob.glob(os.path.join(HERE, "..", "..", "..", "chapters", "34-*"))[0]
BIN = os.path.join(CH, "zig-out", "bin")
CORPUS = os.path.join(CH, "out", "corpus")
RLOAD = os.path.join(BIN, "rload")
bad = 0


def ok(cond, what):
    global bad
    print(("pass  " if cond else "FAIL  ") + what)
    if not cond:
        bad += 1


def values(name):
    t = open(os.path.join(HERE, name), encoding="utf-8").read()
    m = re.search(r"```values\n(.*?)```", t, re.S)
    return dict(l.split(" = ", 1) for l in m.group(1).strip().split("\n"))


def sh(cmd, timeout=120):
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    return p.returncode, p.stdout, p.stderr


# --- the acceptance test: the reference passes, each control is rejected for the reason it was built to show
rc, out, _ = sh([sys.executable, "-I", os.path.join(CH, "accept.py"), RLOAD, CORPUS, "--quiet"], 300)
ok(rc == 0 and "ACCEPTED" in out, "the reference loader is accepted by accept.py")
for fault, needle in (("skip_reloc", "run: relocations"), ("allow_wx", "writable-and-executable"), ("no_seccomp", "forbidden system call"),
                      ("no_rlimit", "address-space limit"), ("wrong_exit", "run: exit-status"), ("keep_handlers", "crashing guest")):
    rc, out, _ = sh([sys.executable, "-I", os.path.join(CH, "accept.py"), os.path.join(BIN, "rload-" + fault), CORPUS, "--quiet"], 300)
    ok(rc != 0 and needle in out, f"control loader {fault}: rejected (a failing check mentions {needle!r})")

# --- exercise 1
v = values("ex1-answer.md")
rc, out, _ = sh([RLOAD, "--explain", os.path.join(BIN, "hello")])
ok(f": {v['hello_type']}, entry {v['hello_entry']}" in out and out.count("  segment ") == int(v["hello_segments"]), "ex1: hello is a fixed-address executable with two segments")
rc, out, _ = sh([RLOAD, "--explain", os.path.join(BIN, "pie_rel_pie")])
ok(v["pie_type"] in out and out.count("  segment ") == int(v["pie_segments"]) and f"relocations: {v['pie_relocations']}" in out, "ex1: pie_rel_pie is position independent, three segments, three relocations")
rc, out, err = sh([RLOAD, "--explain", "/bin/true"])
ok(rc == 3 and f"refused: {v['true_refusal']}:" in err, "ex1: /bin/true is refused with E_INTERP")

# --- exercise 2
v = values("ex2-answer.md")
b = lambda n: os.path.join(CORPUS, "bad", n)
_, out, _ = sh(["readelf", "-lW", b("writable-and-executable")])
ok(re.search(r"LOAD .* RWE ", out) is not None and v["wx_flags"] == "RWE", "ex2: writable-and-executable has a LOAD segment flagged RWE")
_, out, _ = sh(["readelf", "-lW", b("interp")])
ok(re.search(r"^\s+INTERP ", out, re.M) is not None, "ex2: interp has an INTERP program header")
_, out, _ = sh(["readelf", "-lW", b("tls")])
ok(re.search(r"^\s+TLS ", out, re.M) is not None, "ex2: tls has a TLS program header")
_, out, _ = sh(["readelf", "-lW", b("misaligned")])
mism = False
for m in re.finditer(r"^\s+LOAD\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)", out, re.M):
    if int(m.group(1), 16) % 0x1000 != int(m.group(2), 16) % 0x1000:
        mism = True
ok(mism, "ex2: misaligned has a LOAD whose offset and address differ modulo 0x1000")
_, out, _ = sh(["readelf", "-h", b("relocatable")])
ok("Type:" in out and "REL (Relocatable file)" in out, "ex2: relocatable has the type REL")

# --- exercise 3
v = values("ex3-answer.md")
log = tempfile.mktemp(prefix="ch34_strace_")
sh(["strace", "-f", "-qq", "-o", log, "-e", "trace=fork,clone,prlimit64,mmap,mprotect,getrandom,prctl,seccomp,write,exit_group", RLOAD, os.path.join(BIN, "hello")])
lines = open(log).read().split("\n")
os.unlink(log)
names = [re.match(r"\d+\s+(\w+)\(", l).group(1) for l in lines if re.match(r"\d+\s+\w+\(", l)]
# the child's sequence, from the fork: collapse repeats
seq = []
start = next(i for i, n in enumerate(names) if n in ("fork", "clone"))
for n in names[start:]:
    if n == "exit_group":
        break
    if not seq or seq[-1] != n:
        seq.append(n)
want = v["order"].split()
ok(seq == want, f"ex3: the order of the system calls (got {' '.join(seq)})")
ok(names[start:].count("prlimit64") == int(v["prlimit_calls"]), "ex3: four resource limits")
ok(names.index("seccomp", start) < max(i for i, n in enumerate(names) if n == "write"), "ex3: the filter is installed before the guest's write")


# --- exercise 4: evaluate the dumped program with a tiny interpreter
def dump():
    rc, out, _ = sh([RLOAD, "--dump-policy"])
    prog = []
    for l in out.strip().split("\n"):
        m = re.match(r"\d+: code=0x([0-9a-f]+) jt=(\d+) jf=(\d+) k=0x([0-9a-f]+)", l)
        prog.append((int(m.group(1), 16), int(m.group(2)), int(m.group(3)), int(m.group(4), 16)))
    return prog


def evaluate(prog, arch, nr, a0):
    acc, pc = 0, 0
    while True:
        code, jt, jf, k = prog[pc]
        pc += 1
        if code == 0x20:
            acc = {0: nr, 4: arch, 16: a0}[k]
        elif code == 0x15:
            pc += jt if acc == k else jf
        elif code == 0x06:
            return "allow" if k == 0x7FFF0000 else "kill" if k == 0x80000000 else hex(k)


v = values("ex4-answer.md")
prog = dump()
X = 0xC000003E
READ, WRITE, GETPID, EXIT_GROUP = 0, 1, 39, 231
got = {"read": evaluate(prog, X, READ, 0), "write_1": evaluate(prog, X, WRITE, 1), "write_2": evaluate(prog, X, WRITE, 2),
       "write_5": evaluate(prog, X, WRITE, 5), "getpid": evaluate(prog, X, GETPID, 0), "exit_group": evaluate(prog, X, EXIT_GROUP, 0),
       "other_arch": evaluate(prog, 0x40000003, READ, 0)}
for k, want in v.items():
    ok(got[k] == want, f"ex4: {k} -> {want}")
rc, out, err = sh([RLOAD, os.path.join(BIN, "forbidden")])
ok(rc == 4 and "SIGSYS" in err, "ex4: the kernel agrees about getpid (the guest is killed)")
rc, out, err = sh([RLOAD, os.path.join(BIN, "badwrite")])
ok(rc == 4 and "SIGSYS" in err, "ex4: the kernel agrees about write(5)")

# --- exercise 5
v = values("ex5-answer.md")
for mib in (64, 128, 256, 512, 1024):
    rc, out, err = sh([RLOAD, f"--mem={mib}", os.path.join(BIN, "hog")])
    refused = (rc == 9 and out == "brk refused\n")
    want = v[f"mem_{mib}"]
    ok((refused and want == "refused") or (rc == 0 and want == "not refused"), f"ex5: --mem={mib}: {want}")

# --- challenge: RELRO
v = values("challenge-answer.md")
rc, out, err = sh([RLOAD, os.path.join(BIN, "relro_pie")])
ok(rc == 0 and out.strip() == v["reference_output"], "challenge: the reference loader lets the guest write into the RELRO table")
d = tempfile.mkdtemp(prefix="ch34_")
shutil.copytree(os.path.join(CH, "src"), os.path.join(d, "src"))
shutil.copy(os.path.join(CH, "build.zig"), d)
rc, out, err = sh(["patch", "-p0", "-s", "-i", os.path.join(HERE, "challenge.patch")], 60) if False else (subprocess.run(["patch", "-p0", "-s", "-i", os.path.join(HERE, "challenge.patch")], cwd=d, capture_output=True, text=True).returncode, "", "")
ok(rc == 0, "challenge: the patch applies to the chapter's sources")
p = subprocess.run(["zig", "build"], cwd=d, capture_output=True, text=True, timeout=900)
ok(p.returncode == 0, "challenge: the patched loader builds")
if p.returncode == 0:
    rc, out, err = sh([os.path.join(d, "zig-out", "bin", "rload"), os.path.join(d, "zig-out", "bin", "relro_pie")])
    ok(rc == int(v["patched_status"]) and v["patched_signal"] in err, "challenge: the patched loader kills the guest with SIGSEGV")
    rc, out, err = sh([sys.executable, "-I", os.path.join(CH, "accept.py"), os.path.join(d, "zig-out", "bin", "rload"), CORPUS, "--quiet"], 300)
    ok(rc == 0, "challenge: the patched loader is still accepted")
shutil.rmtree(d, ignore_errors=True)

# --- documentation exercise
v = values("doc-answer.md")
rc, out, err = sh([sys.executable, "-I", os.path.join(HERE, "doc_experiment.py")])
lines = dict(l.split(" = ", 1) for l in out.strip().split("\n"))
ok(lines.get("without_no_new_privs") == v["without_no_new_privs"] and lines.get("with_no_new_privs") == v["with_no_new_privs"],
   f"doc: EACCES without no_new_privs, success with it (got {lines})")
rc, out, _ = sh(["sh", "-c", "MANWIDTH=100 man 2 seccomp 2>/dev/null | col -b"])
if rc == 0 and out:
    ok("no_new_privs" in out and "EACCES" in out, "doc: the seccomp(2) man page says so")
else:
    print("skip  doc: man is not installed here")

print("FAILED" if bad else "pass")
sys.exit(1 if bad else 0)
