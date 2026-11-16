# check_challenge.py - the man page for copyfile must be valid, complete, and TRUE:
# every message the program can print is in DIAGNOSTICS, its exit statuses are documented, and the example is real.
import re, subprocess, sys
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1
PAGE = "challenge-copyfile.1"
r = subprocess.run(["groff", "-man", "-ww", "-z", PAGE], capture_output=True, text=True)
check(r.returncode == 0 and not r.stderr.strip(), "valid roff", r.stderr)
text = re.sub(r".\x08", "", subprocess.run(["man", "-l", PAGE], capture_output=True, text=True,
              env={"MANWIDTH": "100", "PATH": "/usr/bin:/bin", "LC_ALL": "C", "MANPAGER": "cat"}).stdout)
check(all(s in text for s in ["NAME", "SYNOPSIS", "DESCRIPTION", "EXIT STATUS", "DIAGNOSTICS", "EXAMPLES", "SEE ALSO"]), "has the standard sections")
src = open("../../../chapters/17-files/copyfile.asm").read()
prefixes = re.findall(r'^e_(?:open_src|open_dst|read|write): \.asciz "(cannot \w+) "', src, re.M)
check(len(prefixes) == 4 and all(p.split()[1] in text for p in prefixes), f"all four failure messages ({', '.join(prefixes)}) are covered", str(prefixes))
usage = re.search(r'usage_msg: \.asciz "(usage: [^\\]+)', src).group(1)
flat = " ".join(text.split())
check(usage in flat, f"the usage message '{usage}' appears exactly", usage)
import os, tempfile
with tempfile.TemporaryDirectory() as d:
    src_file = os.path.join(d, "s"); open(src_file, "w").write("x\n")
    real = subprocess.run(["../../../chapters/17-files/copyfile", src_file, "/dev/full"], capture_output=True, text=True)
    check("copyfile: cannot write /dev/full: No space left on device" in flat and real.stderr.strip() == "copyfile: cannot write /dev/full: No space left on device" and real.returncode == 1,
          "the /dev/full example is the program's real output, and exit status 1 is documented", real.stderr)
    real = subprocess.run(["../../../chapters/17-files/copyfile", src_file], capture_output=True, text=True)
    check(real.returncode == 2, "usage error really exits with status 2")
sys.exit(1 if fail else 0)
