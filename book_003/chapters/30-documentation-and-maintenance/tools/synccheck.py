#!/usr/bin/env python3
"""synccheck.py - the documentation must say what the code does. Compares, for the tally project:

  1. the version: `tally.version` (src/tally.zig), `tally --version`, the footer of both man pages, the top released entry of
     CHANGELOG.md;
  2. the command line: every option the usage text of `tally --help` lists appears in man/tally.1, and every option the man page
     documents is in the usage text;
  3. the configuration: every key that `parseConfig` accepts, and every value of `Mode`, appears in man/tally.conf.5 and docs/config.md;
  4. the exit statuses: the statuses main.zig passes to `std.process.exit` (and 0) are documented in man/tally.1, and no other;
  5. the man pages pass `groff -man -ww` without a warning.
Run from the chapter directory after `zig build`. Prints one line per check; exit status 1 if any fails."""
import os
import re
import subprocess
import sys

ROOT = os.environ.get("TALLY_ROOT") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)


def text(p):
    return open(p, encoding="utf-8").read()


def unroff(s):
    return s.replace("\\-", "-").replace("\\fB", "").replace("\\fR", "").replace("\\fI", "")


fails = 0


def check(name, ok, detail=""):
    global fails
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else f": {detail}"))
    fails += not ok


src, main_zig = text("src/tally.zig"), text("src/main.zig")
man1, man5, cfgdoc, changelog = text("man/tally.1"), text("man/tally.conf.5"), text("docs/config.md"), text("CHANGELOG.md")

ver = re.search(r'pub const version = "([\d.]+)"', src).group(1)
tool = subprocess.run(["zig-out/bin/tally", "--version"], capture_output=True, text=True).stdout.strip()
top = re.search(r"^## \[(\d+\.\d+\.\d+)\]", changelog, re.M).group(1)
th = [re.search(r'"tally ([\d.]+)"', m).group(1) for m in (man1, man5)]
check("version: library, tool, man pages and changelog agree", tool == f"tally {ver}" and top == ver and th == [ver, ver],
      f"library {ver}, tool '{tool}', changelog {top}, man pages {th}")

usage = subprocess.run(["zig-out/bin/tally", "--help"], capture_output=True, text=True).stdout
in_usage = set(re.findall(r"(?<![\w-])(--?[a-z][a-z-]*)", usage))
opts_lines = man1.split(".SH OPTIONS")[1].split(".SH EXIT STATUS")[0].split("\n")
# each option is introduced by `.TP` and named on the line after it
in_man = {o for i, l in enumerate(opts_lines) if l == ".TP" for o in re.findall(r"(?<![\w-])(--?[a-z][a-z-]*)", unroff(opts_lines[i + 1]))}
check("command line: --help and the man page list the same options", in_usage == in_man,
      f"only in usage: {sorted(in_usage - in_man)}, only in man page: {sorted(in_man - in_usage)}")

keys = set(re.findall(r'std\.mem\.eql\(u8, key, "(\w+)"\)', src))
values = set(re.findall(r"pub const Mode = enum \{ ([\w, ]+) \}", src)[0].replace(" ", "").split(","))
c5, cd = unroff(man5), cfgdoc
missing = [k for k in keys | values if k not in c5 or k not in cd]
check(f"configuration: keys {sorted(keys)} and values {sorted(values)} are in tally.conf(5) and config.md", not missing, f"missing: {missing}")

exits = set(re.findall(r"std\.process\.exit\((\d+)\)", main_zig)) | {"0"}
documented = set(re.findall(r"^\.B (\d)$", man1.split(".SH EXIT STATUS")[1].split(".SH FILES")[0], re.M))
check(f"exit statuses {sorted(exits)} are the documented ones", exits == documented, f"code {sorted(exits)}, man page {sorted(documented)}")

g = subprocess.run(["groff", "-man", "-ww", "-z", "man/tally.1", "man/tally.conf.5"], capture_output=True, text=True)
check("man pages: groff -ww reports no warning", g.returncode == 0 and not g.stderr.strip(), g.stderr.strip())
sys.exit(1 if fails else 0)
