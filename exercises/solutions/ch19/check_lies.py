# check_lies.py - prove, by experiment, the three false statements in chapters/19-documentation/lying-manual.1.
#   1. NAME: "any character is allowed, including accented letters"      -> the program rejects non-ASCII names
#   2. FILES: "level, 1 to 20"                                           -> a level of 15 is rejected: the range is 1 to 14
#   3. EXIT STATUS: "3 ... End of input before the quit command"         -> end of input exits with 0
import os, subprocess, sys, tempfile
P = "../../../projects/ose-character-manager/ch18-invariants/character"
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1
def run(text):
    return subprocess.run([P], input=text.encode(), capture_output=True, timeout=20)

r = run("3\ncafé\n")                      # the name prompt asks again after an error; end of input then cancels it
check("plain ASCII" in r.stdout.decode(errors="replace") and b"Updated." not in r.stdout, "lie 1: editing a name to 'café' is refused (Names may use only letters, digits, spaces and punctuation (plain ASCII))", r.stdout.decode(errors="replace")[-300:])
with tempfile.TemporaryDirectory() as d:
    f = os.path.join(d, "x.ini")
    open(f, "w").write("format=1\n[character]\nname=A\nclass=Fighter\nlevel=15\nxp=0\nhp=1\nhp_max=1\nstr=10\nint=10\nwis=10\ndex=10\ncon=10\ncha=10\n")
    out = run(f"l\n{f}\nq\n").stdout.decode()
    check("Line 5: a whole number in the allowed range was expected." in out, "lie 2: a level of 15 is rejected at line 5, so the range is not 1 to 20", out[-300:])
r = run("")
check(r.returncode == 0, "lie 3: end of input exits with status 0, not 3", str(r.returncode))
sys.exit(1 if fail else 0)
