#!/usr/bin/env python3
"""check_ch02.py - re-derive the answers of Chapter 2's exercises, and check Appendix B's quotations of Ghidra's own
documentation against the installation (run from anywhere). Needs Ghidra (GHIDRA_INSTALL_DIR, ~/ghidra*, or /stuff/tools/ghidra*)."""
import glob, html, os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
BOOK = os.path.join(HERE, "..", "..", "..")
CH1 = os.path.join(BOOK, "chapters", "01-what-is-reverse-engineering")
CH2 = os.path.join(BOOK, "chapters", "02-building-the-analysis-workbench")
GHIDRA_SH = os.path.join(BOOK, "tools", "ghidra.sh")
APPB = os.path.join(BOOK, "appendices", "B-ghidra-installation-and-workflow.md")
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def sh(cmd, cwd=None, env=None):
    p = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, timeout=300, env=env)
    return p.returncode, p.stdout + p.stderr


def find_ghidra():
    for c in [os.environ.get("GHIDRA_INSTALL_DIR", "")] + sorted(glob.glob(os.path.expanduser("~/ghidra*"))) + sorted(glob.glob("/stuff/tools/ghidra*")):
        if c and os.path.exists(os.path.join(c, "Ghidra", "application.properties")):
            return c
    sys.exit("check_ch02.py: Ghidra not found (set GHIDRA_INSTALL_DIR)")


G = find_ghidra()
os.environ["GHIDRA_INSTALL_DIR"] = G
subprocess.run(["make", "-s"], cwd=CH2, check=True)
hs, hss = os.path.join(CH1, "hello-secret"), os.path.join(CH1, "hello-secret-stripped")

# ex1: check_workbench.sh, and with ltrace hidden
rc, out = sh("./check_workbench.sh", cwd=CH2)
check(rc == 0 and "MISSING" not in out, "ex1: check_workbench.sh exits 0 with nothing MISSING here")
tmpbin = tempfile.mkdtemp()
for f in os.listdir("/usr/bin"):
    if f != "ltrace":
        try:
            os.symlink("/usr/bin/" + f, os.path.join(tmpbin, f))
        except OSError:
            pass
rc, out = sh("./check_workbench.sh", cwd=CH2, env={"PATH": tmpbin, "HOME": os.environ["HOME"], "GHIDRA_INSTALL_DIR": G})
check(rc == 1 and re.search(r"MISSING\s+ltrace\s+\(required\)", out) is not None, "ex1: without ltrace the script prints 'MISSING ltrace (required)' and exits 1")
shutil.rmtree(tmpbin)

# ex2: stripped vs unstripped function lists
def funcs(binary):
    rc, out = sh(f"{GHIDRA_SH} {binary} functions")
    return [tuple(l.split(None, 2)) for l in out.strip().split("\n") if l.strip()]
fa, fb = funcs(hs), funcs(hss)
check([(a, s) for a, s, n in fa if a != "00401080"] == [(a, s) for a, s, n in fb] and [n for a, s, n in fa if a == "00401080"] == ["_dl_relocate_static_pie"], f"ex2: the same functions (address and size) are found with and without symbols ({len(fb)} of {len(fa)}), except the symbol-only stub _dl_relocate_static_pie")
na, nb = {a: n for a, s, n in fa}, {a: n for a, s, n in fb}
check(na["00401136"] == "main" and nb["00401136"] == "FUN_00401136" and nb["00401050"] == "entry" and na["00401050"] == "_start", "ex2: main -> FUN_00401136 and _start -> entry when stripped")
check(all(nb[a] == na[a] for a in na if na[a] in ("puts", "strcmp", "__libc_start_main")), "ex2: the imported names (puts, strcmp, __libc_start_main) survive stripping")

# ex3: decompiling by address gives the same body
_, da = sh(f"{GHIDRA_SH} {hs} decompile main")
_, db = sh(f"{GHIDRA_SH} {hss} decompile 0x401136")
check(da.replace("main", "NAME") == db.replace("FUN_00401136", "NAME") and 'strcmp(*(char **)(param_2 + 8),"open-sesame")' in db, "ex3: the stripped program's decompilation equals the unstripped one apart from the function name")
_, st = sh(f"{GHIDRA_SH} {hs} strings")
check("00402027 open-sesame" in st, "ex3: Ghidra's strings list open-sesame at 00402027")

# ex4: gdb print elements
_, a = sh("gdb -q -batch -ex 'show print elements' 2>&1 | tail -1")
_, b = sh("gdb -q -batch -ex 'set print elements 64' -ex 'show print elements' 2>&1 | tail -1")
check("is 200." in a and "is 64." in b, "ex4: print elements defaults to 200 and can be set to 64")

# ex5: an 8 KiB write through an overlay leaves the base unchanged
d = tempfile.mkdtemp()
sh("qemu-img create -q -f raw base.img 1M && qemu-img create -q -f qcow2 -b base.img -F raw overlay.qcow2", cwd=d)
h0 = sh("sha256sum base.img", cwd=d)[1]
sh("qemu-io -c 'write -P 0xAA 4096 8192' overlay.qcow2", cwd=d)
h1 = sh("sha256sum base.img", cwd=d)[1]
check(h0 == h1 and os.path.getsize(os.path.join(d, "overlay.qcow2")) > 8192, f"ex5: base unchanged after an 8 KiB write; the overlay is {os.path.getsize(os.path.join(d, 'overlay.qcow2'))} bytes")
shutil.rmtree(d)
_, demo = sh("./snapshot-demo.sh", cwd=CH2)
check(demo.count("30e14955ebf1") == 3, "ex5: snapshot-demo.sh shows the same base hash three times")

# ex6: record-sample.sh
rec = lambda f: dict(l.split(":", 1) for l in sh(f"./record-sample.sh {f}", cwd=CH2)[1].strip().split("\n") if ":" in l)
a, b = rec(hs), rec(os.path.join(CH1, "hello-vault"))
check(a["sha256"] != b["sha256"] and a["size"] != b["size"] and a["type"] == b["type"], "ex6: the two samples differ in sha256 and size and share a type line")
d = tempfile.mkdtemp()
shutil.copy(hs, os.path.join(d, "copy"))
c0 = rec(os.path.join(d, "copy"))
with open(os.path.join(d, "copy"), "ab") as f:
    f.write(b"x")
c1 = rec(os.path.join(d, "copy"))
check(c0["sha256"] == a["sha256"] and c1["sha256"] != c0["sha256"] and int(c1["size"].split()[0]) == int(c0["size"].split()[0]) + 1 and c1["type"] == c0["type"], "ex6: one appended byte changes the hash and the size and not the type")
shutil.rmtree(d)

# challenge: new-case.sh
NC = os.path.join(HERE, "challenge-new-case.sh")
d = tempfile.mkdtemp()
rc, out = sh(f"{NC} hs {hs}", cwd=d)
case = os.path.join(d, "case-hs")
ok = rc == 0 and out.strip() == "case-hs" and all(os.path.isdir(os.path.join(case, x)) for x in ("sample", "notes", "out", "work"))
check(ok, "challenge: new-case.sh creates sample/ notes/ out/ work/ and prints the directory")
smp = os.path.join(case, "sample", "hello-secret")
check(os.path.exists(smp) and not os.access(smp, os.W_OK) and open(smp, "rb").read() == open(hs, "rb").read(), "challenge: the sample copy is identical and read-only")
log = open(os.path.join(case, "notes", "log.md")).read()
check("sha256:" in log and "Prediction:" in log and "Investigation log: hello-secret" in log, "challenge: notes/log.md has the recorded header and the template")
check(" main" in open(os.path.join(case, "out", "functions.txt")).read() and "open-sesame" in open(os.path.join(case, "out", "strings.txt")).read(), "challenge: out/functions.txt and out/strings.txt came from Ghidra")
rc, out = sh(f"{NC} hs {hs}", cwd=d)
check(rc != 0 and "already exists" in out, "challenge: a second run refuses to overwrite")
rc, out = sh(f"{NC} x {d}/nonexistent", cwd=d)
check(rc != 0 and "no such sample" in out, "challenge: a missing sample gives a clear error")
subprocess.run(["chmod", "-R", "u+w", d])
shutil.rmtree(d)

# doc: Ghidra's own documentation, and the headless experiment
gs = open(os.path.join(G, "GettingStarted.md")).read()
check("Java 25 64-bit Runtime and Development Kit (JDK)" in gs, "doc (a): GettingStarted.md requires 'Java 25 64-bit Runtime and Development Kit (JDK)'")
props = open(os.path.join(G, "Ghidra", "application.properties")).read()
check("application.java.min=25" in props, "doc (a): application.properties: application.java.min=25")
rd = html.unescape(re.sub(r"<[^>]+>", " ", open(os.path.join(G, "support", "analyzeHeadlessREADME.html")).read()))
check(all(x in rd for x in ("-deleteProject", "-overwrite", "-analysisTimeoutPerFile")), "doc (b)(c): analyzeHeadlessREADME documents -deleteProject, -overwrite, -analysisTimeoutPerFile")
d = tempfile.mkdtemp()
AH = os.path.join(G, "support", "analyzeHeadless")
run = lambda extra: sh(f"{AH} {d} p -import {hs} -noanalysis {extra}")[1]
o1, o2, o3 = run(""), run(""), run("-overwrite")
check("Import succeeded" in o1 and "Found conflicting program file in project: /hello-secret" in o2 and "Import failed" in o2 and "Removed conflicting program file from project: /hello-secret" in o3, "doc (b): second import fails with 'conflicting program file'; -overwrite removes it and imports")
sh(f"{AH} {d} q -import {hs} -noanalysis -deleteProject")
check(not os.path.exists(os.path.join(d, "q.gpr")) and os.path.exists(os.path.join(d, "p.gpr")), "doc (b): -deleteProject leaves no project behind")
shutil.rmtree(d)

# Appendix B: its quotations of the shipped documentation
app = open(APPB).read()
cs = open(os.path.join(G, "docs", "CheatSheet.html")).read()
rows = {}
for r in re.findall(r"<tr[^>]*>(.*?)</tr>", cs, re.S):
    cells = [html.unescape(re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", c))).strip() for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", r, re.S)]
    if len(cells) >= 2:
        rows[cells[0]] = cells[1]
want = {"Go To": "G", "Disassemble": "D", "Clear Code/Data": "C", "Define Data": "T", "Repeat Define Data": "Y", "Decompiler": "Ctrl + E",
        "Retype Variable Variable in decompiler": "Ctrl + L", "Search Program Text": "Ctrl + Shift + E", "Search Memory": "S",
        "Assemble": "Ctrl + Shift + G", "Bookmarks": "Ctrl + B", "Import File 1": "I", "New Project": "Ctrl + N", "Create Pointer 2": "P",
        "Cycle Integer Types": "B", "Redo": "Ctrl + Shift + Z", "Undo": "Ctrl + Z", "Previous Function": "Ctrl + ↑"}
miss = [k for k, v in want.items() if rows.get(k) != v]
check(not miss, f"appendix B: {len(want)} shortcuts of the table match docs/CheatSheet.html" + (f" (mismatch: {miss})" if miss else ""))
for k in ("Ctrl+E", "Ctrl+L", "Ctrl+Shift+E", "Ctrl+Shift+G", "Ctrl+B", "Ctrl+N", "Ctrl+↓"):
    check(k in app, f"appendix B mentions the shortcut {k}")
launch = open(os.path.join(G, "support", "launch.sh")).read()
check("Unable to prompt user for JDK path, no TTY detected." in launch and "Failed to find a supported JDK." in launch, "appendix B: the two JDK error messages are in support/launch.sh")
check("Unable to prompt user for JDK path, no TTY detected." in app and "Failed to find a supported JDK." in app, "appendix B: and are in the troubleshooting table")
check("Do not extract Ghidra on top of an existing installation" in gs and "dual monitors strongly suggested" in gs.lower(), "appendix B: the install notes quote GettingStarted.md")
check(os.path.exists(os.path.join(G, "docs", "GhidraAPI_javadoc.zip")), "appendix B: docs/GhidraAPI_javadoc.zip exists")
check(re.search(r"2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67", app) is not None, "appendix B: the SHA-256 of the 12.2 release is printed")

sh("make -s clean", cwd=CH2)
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
