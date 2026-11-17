#!/usr/bin/env python3
"""ex6_lineendings.py - Chapter 22, exercise 6. Run from anywhere; needs `make` in the chapter, wine."""
import os, shutil, subprocess, sys
CH = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "22-comparing-linux-and-windows-builds"))
env = dict(os.environ, WINEDEBUG="-all")


def out(cmd):
    if cmd[0] == "wine" and shutil.which("xvfb-run"):
        cmd = ["xvfb-run", "-a"] + cmd
    return subprocess.run(cmd, cwd=CH, capture_output=True, env=env, check=True).stdout


lin = out(["./out/linux/wcount-clang", "samples/sample.txt"])
win = out(["wine", "out/windows/wcount-clang.exe", "samples/sample.txt"])
winb = out(["wine", "out/windows/wcount-clang.exe", "-b", "samples/sample.txt"])
ok = True
for what, cond in [("Linux output has no CR", b"\r" not in lin and lin.endswith(b"\n")),
                   ("Windows output (text mode) ends in CR LF", win.endswith(b"\r\n")),
                   ("Windows output with -b has no CR", b"\r" not in winb),
                   ("Linux and Windows -b outputs are identical apart from the platform name",
                    lin.replace(b"(linux)", b"(PLATFORM)") == winb.replace(b"(windows)", b"(PLATFORM)"))]:
    print(("pass  " if cond else "FAIL  ") + what)
    ok &= cond
sys.exit(0 if ok else 1)
