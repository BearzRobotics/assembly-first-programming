#!/usr/bin/env python3
"""check_ch33.py - verify the reference investigation of Chapter 33 against the sample (run `make` in the chapter directory first).

Every factual claim of reference-report.md carries a tag [Cnn]. This script registers one check per claim, runs them against
out/histo, out/histo2 and the answer keys, and fails if the report cites a tag that has no check, or a check has no tag.
  check_ch33.py               run everything
  check_ch33.py --list-claims print how many claims there are
"""
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "33-project-stripped-linux-utility")
CH = os.path.normpath(CH)
H = os.path.join(CH, "out", "histo")
H2 = os.path.join(CH, "out", "histo2")
KEY = os.path.join(CH, "out", "histo_key")
KEY2 = os.path.join(CH, "out", "histo2_key")
DATA = os.path.join(CH, "out", "data")
GHIDRA = os.path.join(CH, "..", "..", "tools", "ghidra.sh")
FINDMAIN = os.path.join(CH, "..", "04-reading-disassembly", "findmain.py")

CLAIMS = {}


def claim(n, text):
    def deco(fn):
        CLAIMS[f"C{n:02d}"] = (text, fn)
        return fn
    return deco


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=300, **kw)


def run(prog, args=(), stdin="", env=None, cwd=None):
    """Run a program with a clean environment (HOME and cwd are throwaway directories unless given)."""
    tmp = cwd or tempfile.mkdtemp(prefix="h32-")
    home = os.path.join(tmp, "home")
    os.makedirs(home, exist_ok=True)
    e = {"PATH": os.environ["PATH"], "HOME": home, "LC_ALL": "C"}
    e.update(env or {})
    p = subprocess.run([prog, *args], input=stdin, capture_output=True, text=True, cwd=tmp, env=e, timeout=60)
    return p.returncode, p.stdout, p.stderr, tmp


def nums(*vals):
    return "".join(f"{v}\n" for v in vals)


def symbols(binary):
    """name -> (address, size) of the text symbols of an unstripped build."""
    out = {}
    for line in sh(["nm", "-S", binary]).stdout.splitlines():
        m = re.match(r"([0-9a-f]+) ([0-9a-f]+) [tT] (\S+)$", line)
        if m:
            out[m.group(3).split(".")[0] if ".cold" not in m.group(3) else m.group(3)] = (int(m.group(1), 16), int(m.group(2), 16))
    return out


PROGRAM = ["main", "add_value", "print_histogram", "print_stats", "usage", "load_config", "read_stream", "find_config", "cmp_double"]


def disasm(binary, start, size):
    txt = sh(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={start:#x}", f"--stop-address={start + size:#x}", binary]).stdout
    return [m.groups() for m in (re.match(r"\s+([0-9a-f]+):\s+(\w+)\s*(.*)", l) for l in txt.splitlines()) if m]


def calls_of(binary, syms, name):
    addr, size = syms[name]
    called = set()
    for _, op, args in disasm(binary, addr, size):
        m = re.match(r"([0-9a-f]+)\s*(?:<(.*?)>)?", args)
        if op in ("call", "jmp") and m:
            target = int(m.group(1), 16)
            for other, (a, s) in syms.items():
                if other != name and not other.endswith(".cold") and a <= target < a + s and other in PROGRAM:
                    called.add(other)
        if op == "lea":
            mm = re.search(r"# ([0-9a-f]+)", args)
            if mm:
                target = int(mm.group(1), 16)
                for other, (a, s) in syms.items():
                    if other in PROGRAM and a == target and other != name:
                        called.add(other)
    return called


GH = {}


def ghidra_functions():
    if "f" not in GH:
        out = sh([GHIDRA, H, "functions"]).stdout
        GH["f"] = {int(m.group(1), 16) - 0x100000: (int(m.group(2)), m.group(3)) for m in re.finditer(r"^([0-9a-f]{8})\s+(\d+)\s+(\S+)$", out, re.M)}
    return GH["f"]


# ---------------------------------------------------------------------------------------------------------------- identification
@claim(1, "ELF 64-bit x86-64 PIE, dynamically linked with the usual interpreter, stripped (no .symtab)")
def c01():
    h = sh(["readelf", "-h", H]).stdout
    d = sh(["readelf", "-d", H]).stdout
    l = sh(["readelf", "-l", H]).stdout
    s = sh(["readelf", "-S", H]).stdout
    f = sh(["file", H]).stdout
    return ("ELF64" in h and "DYN (Position-Independent Executable file)" in h and "Advanced Micro Devices X86-64" in h
            and "/lib64/ld-linux-x86-64.so.2" in l and "PIE" in d and ".symtab" not in s and "stripped" in f and "not stripped" not in f)


@claim(2, "the .comment section names GCC 15.2.0 (Ubuntu)")
def c02():
    return "GCC: (Ubuntu 15.2.0" in sh(["readelf", "-p", ".comment", H]).stdout


@claim(3, "needs libm.so.6 and libc.so.6, in that order")
def c03():
    return re.findall(r"Shared library: \[(.*?)\]", sh(["readelf", "-d", H]).stdout) == ["libm.so.6", "libc.so.6"]


@claim(4, "29 undefined dynamic symbols")
def c04():
    return len([l for l in sh(["nm", "-D", H]).stdout.splitlines() if re.match(r"\s+U ", l)]) == 29


@claim(5, "its imports are files, text, memory, math, sort, environment and options; none is a network, process or deletion function")
def c05():
    imp = {re.sub(r"@.*", "", l.split()[-1]) for l in sh(["nm", "-D", "--undefined-only", H]).stdout.splitlines()}
    have = {"fopen", "fclose", "fgets", "fwrite", "access", "getenv", "getopt_long", "strtod", "calloc", "realloc", "free", "qsort", "floor", "sqrt",
            "strchr", "strcmp", "strerror", "perror", "__printf_chk", "__fprintf_chk", "exit"}
    never = {"socket", "connect", "bind", "send", "recv", "fork", "execve", "execv", "system", "popen", "unlink", "remove", "rename", "mkdir", "dlopen",
             "signal", "sigaction", "setenv", "putenv", "chmod", "kill", "getpwuid", "time", "fread", "scanf", "sscanf", "malloc"}
    return have <= imp and not (never & imp)


# ---------------------------------------------------------------------------------------------------------------- Ghidra and structure
@claim(6, "Ghidra finds seven of the program's nine functions and misses main and cmp_double")
def c06():
    syms = symbols(KEY)
    found = ghidra_functions()
    want = {"add_value", "print_histogram", "print_stats", "usage", "load_config", "read_stream", "find_config"}
    ok = all(syms[n][0] in found for n in want)
    return ok and syms["main"][0] not in found and syms["cmp_double"][0] not in found


@claim(7, "main is found from the start-up code: the instruction before __libc_start_main loads its address (findmain.py)")
def c07():
    out = sh(["python3", FINDMAIN, H]).stdout
    return f"main is at {symbols(KEY)['main'][0]:#x}" in out


@claim(8, "the call graph: main calls the six functions, read_stream calls add_value, print_histogram passes cmp_double to qsort, nothing else calls anything of the program's")
def c08():
    syms = symbols(KEY)
    # the stripped binary has the same code at the same addresses: check the edges on the stripped one
    want = {"main": {"usage", "find_config", "load_config", "read_stream", "print_histogram", "print_stats"}, "read_stream": {"add_value"},
            "print_histogram": {"cmp_double"}}
    got = {n: calls_of(H, syms, n) for n in PROGRAM}
    bad = {n: (got[n], want.get(n, set())) for n in PROGRAM if got[n] != want.get(n, set())}
    return (not bad, bad)


@claim(9, "the stripped file has the same code at the same addresses as the symbolised build")
def c09():
    a = sh(["objdump", "-d", "--no-show-raw-insn", "-j", ".text", H]).stdout.split("Disassembly of section .text:")[1]
    b = sh(["objdump", "-d", "--no-show-raw-insn", "-j", ".text", KEY]).stdout.split("Disassembly of section .text:")[1]
    strip = lambda t: [re.sub(r"\s*<.*?>|\s*#.*", "", l) for l in t.splitlines() if re.match(r"\s+[0-9a-f]+:", l)]
    return strip(a) == strip(b)


# ---------------------------------------------------------------------------------------------------------------- configuration
@claim(10, "the configuration file is searched in this order: -c, $HISTO_CONF, ./histo.conf, ~/.histo.conf (first that exists wins; none: width 10)")
def c10():
    tmp = tempfile.mkdtemp(prefix="h32-")
    home = os.path.join(tmp, "home")
    os.makedirs(home)
    files = {"c": "width=100\n", "e": "width=25\n"}
    for n, t in files.items():
        open(os.path.join(tmp, n + ".conf"), "w").write(t)
    first = lambda args=(), env=None: run(H, ["--csv", *args], "1\n", env, tmp)[1].splitlines()[0]
    ok = first() == "0,10,1"
    open(os.path.join(home, ".histo.conf"), "w").write("width=5\n")
    ok &= first() == "0,5,1"
    open(os.path.join(tmp, "histo.conf"), "w").write("width=50\n")
    ok &= first() == "0,50,1"
    ok &= first(env={"HISTO_CONF": os.path.join(tmp, "e.conf")}) == "0,25,1"
    ok &= first(["-c", os.path.join(tmp, "c.conf")], {"HISTO_CONF": os.path.join(tmp, "e.conf")}) == "0,100,1"
    return ok


@claim(11, "the four keys width, max_bar, max_bad and fill; an unknown key and a line without = produce a warning and are skipped; comments and blank lines are ignored")
def c11():
    tmp = tempfile.mkdtemp(prefix="h32-")
    conf = os.path.join(tmp, "x.conf")
    open(conf, "w").write("# comment\n\nwidth=20\nmax_bar=5\nfill=*\ncolour=red\nnoequals\nmax_bad=99\n")
    rc, out, err, _ = run(H, ["-c", conf], nums(1, 2, 3, 25, "x"), cwd=tmp)
    return (rc, out.splitlines(), err.splitlines()) == (0, ["[0,20)     3 *****", "[20,40)     1 **"],
                                                         [f"histo: {conf}:6: unknown key 'colour'", f"histo: {conf}:7: no '='",
                                                          "histo: <stdin>:5: not a number"])


@claim(12, "spaces around = break the key: 'width = 25' is an unknown key 'width ' (width stays 10); spaces before the key or after the value are harmless")
def c12():
    tmp = tempfile.mkdtemp(prefix="h32-")
    conf = os.path.join(tmp, "x.conf")
    open(conf, "w").write("width = 25\n")
    rc, out, err, _ = run(H, ["--csv", "-c", conf], "5\n", cwd=tmp)
    ok = out == "0,10,1\n" and "unknown key 'width '" in err
    open(conf, "w").write("   width=25   \n")
    ok &= run(H, ["--csv", "-c", conf], "5\n", cwd=tmp)[1] == "0,25,1\n"
    open(conf, "w").write("width= 25\n")
    ok &= run(H, ["--csv", "-c", conf], "5\n", cwd=tmp)[1] == "0,25,1\n"
    return ok


@claim(13, "-w and -m override the file; -w 0 and -m 0 are ignored; a width that is not positive in the file is an error (exit 1)")
def c13():
    tmp = tempfile.mkdtemp(prefix="h32-")
    conf = os.path.join(tmp, "x.conf")
    open(conf, "w").write("width=50\n")
    ok = run(H, ["--csv", "-c", conf, "-w", "5"], "7\n", cwd=tmp)[1] == "5,10,1\n"
    ok &= run(H, ["--csv", "-c", conf, "-w", "0"], "7\n", cwd=tmp)[1] == "0,50,1\n"
    open(conf, "w").write("width=-5\n")
    rc, out, err, _ = run(H, ["-c", conf], "7\n", cwd=tmp)
    ok &= (rc, out, err) == (1, "", "histo: width must be positive\n")
    ok &= run(H, ["-m", "0"], nums(1, 1, 1))[1] == "[0,10)     3 " + "#" * 40 + "\n"
    return ok


# ---------------------------------------------------------------------------------------------------------------- exit statuses
@claim(14, "exit status 0 success; 1 invalid option; 2 no data; 3 a missing input or configuration file; 4 only when calloc or realloc fails (the .cold paths: perror, then exit(4))")
def c14():
    ok = run(H, [], "1\n")[0] == 0
    rc, out, err, _ = run(H, ["-z"])
    ok &= rc == 1 and err.startswith(f"{H}: invalid option -- 'z'\nusage: histo")
    rc, out, err, _ = run(H, [os.path.join(DATA, "empty.txt")])
    ok &= (rc, err) == (2, "histo: no data\n")
    rc, out, err, _ = run(H, ["/nonexistent"])
    ok &= (rc, err) == (3, "histo: /nonexistent: No such file or directory\n")
    rc, out, err, _ = run(H, ["-c", "/nonexistent"], "1\n")
    ok &= (rc, err) == (3, "histo: cannot read config /nonexistent\n")
    syms = symbols(KEY)
    for cold in ("add_value.cold", "print_histogram.cold"):
        a, s = syms[cold]
        ins = [(op, args) for _, op, args in disasm(H, a, s)]
        ok &= ins[-2:] == [("mov", "edi,0x4"), ("call", ins[-1][1])] and "exit@plt" in ins[-1][1] and any("perror@plt" in x[1] for x in ins)
    return ok


@claim(15, "the bad-line threshold: exit 2 when bad*100 > max_bad*lines, default max_bad 10; the histogram is still printed; max_bad in the file changes it")
def c15():
    one_bad = nums(*range(1, 10)) + "x\n"
    two_bad = nums(*range(1, 9)) + "x\ny\n"
    ok = run(H, ["-q"], one_bad)[0] == 0
    rc, out, err, _ = run(H, ["-q"], two_bad)
    ok &= rc == 2 and err == "histo: too many bad lines (2 of 10)\n" and out.startswith("[0,10)")
    tmp = tempfile.mkdtemp(prefix="h32-")
    conf = os.path.join(tmp, "x.conf")
    mostly = open(os.path.join(DATA, "mostly-bad.txt")).read()
    open(conf, "w").write("max_bad=60\n")
    ok &= run(H, ["-q", "-c", conf], mostly, cwd=tmp)[0] == 0
    open(conf, "w").write("max_bad=59\n")
    ok &= run(H, ["-q", "-c", conf], mostly, cwd=tmp)[0] == 2
    return ok


@claim(16, "what counts as a bad line: anything strtod does not consume entirely, and nan or inf; hex (0x10) and exponents (1e3) are numbers; comments and blank lines are not counted")
def c16():
    good = nums("0x10", "1e1", "  7  ", "0", "+3")
    rc, out, err, _ = run(H, ["-s", "--csv"], good)
    ok = rc == 0 and err == "" and out.splitlines()[0] == "0,10,3" and "n=5" in out
    for bad in ("abc", "12abc", "nan", "inf", "-inf", "7 8", "5 # trailing"):
        rc, out, err, _ = run(H, ["--audit"], nums(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, bad))
    tmp = tempfile.mkdtemp(prefix="h32-")
    for bad in ("abc", "12abc", "nan", "inf", "-inf", "7 8", "5 # trailing"):
        run(H, ["--audit", "-q"], nums(*range(1, 20)) + bad + "\n", cwd=tmp)
        ok &= open(os.path.join(tmp, "histo.audit")).read() == "lines=20 bad=1 values=19\n"
    run(H, ["--audit", "-q"], "# c\n\n1\n  \n2\n", cwd=tmp)
    ok &= open(os.path.join(tmp, "histo.audit")).read() == "lines=2 bad=0 values=2\n"
    return ok


@claim(17, "a line longer than 127 characters is read as several pieces (the buffer is 128 bytes): 130 digits are two numbers")
def c17():
    rc, out, err, _ = run(H, ["-s", "-q"], "9" * 130 + "\n")
    return re.search(r"n=2 min=999 max=1e\+127", out) is not None


@claim(18, "HISTO_STRICT, set to anything (even empty), stops at the first bad line: status 2, a message, no histogram; without a bad line it changes nothing")
def c18():
    rc, out, err, _ = run(H, [], nums(1, 2) + "x\n3\n", {"HISTO_STRICT": ""})
    ok = (rc, out, err) == (2, "", "histo: <stdin>:3: not a number\nhisto: strict mode: stopping at the first bad line\n")
    ok &= run(H, [], nums(1, 2), {"HISTO_STRICT": "1"})[1:3] == run(H, [], nums(1, 2))[1:3]
    return ok


@claim(19, "--audit (not in --help; --a is enough) writes histo.audit in the current directory: lines, bad, values; it is written before the no-data and bad-lines exits, not in strict stops, not when an input is missing")
def c19():
    tmp = tempfile.mkdtemp(prefix="h32-")
    ap = os.path.join(tmp, "histo.audit")
    run(H, ["--a"], nums(4, 5, 6), cwd=tmp)
    ok = open(ap).read() == "lines=3 bad=0 values=3\n"
    os.remove(ap)
    ok &= run(H, ["--audit", "-q"], "x\n", cwd=tmp)[0] == 2 and open(ap).read() == "lines=1 bad=1 values=0\n"
    os.remove(ap)
    run(H, ["--audit"], "x\n", {"HISTO_STRICT": "1"}, cwd=tmp)
    ok &= not os.path.exists(ap)
    run(H, ["--audit", "/nonexistent"], cwd=tmp)
    ok &= not os.path.exists(ap)
    return ok and "--audit" not in run(H, ["--help"])[1] and run(H, ["--help"])[0] == 0


# ---------------------------------------------------------------------------------------------------------------- behaviour
@claim(20, "buckets are [lo,hi) with lo = floor(v/width)*width (10 is in [10,20); negative numbers go down); only non-empty buckets print; a bar is ceil(count*max_bar/maxcount) long")
def c20():
    rc, out, err, _ = run(H, ["--csv"], nums(0, 10, 19.99, 20, -5, -10, 7))
    ok = out == "-10,0,2\n0,10,2\n10,20,2\n20,30,1\n"
    rc, out, err, _ = run(H, [], nums(1, 12, 12, 12))
    ok &= out == "[0,10)     1 " + "#" * 14 + "\n[10,20)     3 " + "#" * 40 + "\n"
    ok &= run(H, ["--csv"], "-0\n")[1] == "-0,10,1\n"        # a quirk: negative zero keeps its sign in the label
    return ok


@claim(21, "-s prints one line after the histogram: n, min, max, mean and the population standard deviation (divides by n) with three decimals")
def c21():
    vals = [5, 15, 15, 25, 25, 25, 35]
    mean = sum(vals) / 7
    sd = (sum((v - mean) ** 2 for v in vals) / 7) ** 0.5
    out = run(H, ["-s"], nums(*vals))[1].splitlines()[-1]
    return out == f"n=7 min=5 max=35 mean={mean:.3f} sd={sd:.3f}"


@claim(22, "input is standard input when no file is given; '-' is standard input; files are concatenated; a missing file ends the run with status 3 before any output")
def c22():
    tmp = tempfile.mkdtemp(prefix="h32-")
    a, b = os.path.join(tmp, "a"), os.path.join(tmp, "b")
    open(a, "w").write("1\n")
    open(b, "w").write("2\n")
    ok = run(H, ["--csv", a, "-", b], "3\n", cwd=tmp)[1] == "0,10,3\n"
    rc, out, err, _ = run(H, ["--csv", a, "/nonexistent", b], cwd=tmp)
    return ok and (rc, out) == (3, "")


@claim(23, "getopt_long accepts any unambiguous abbreviation of a long option (--cs, --a, --h), and -- ends the options so that a file called -s can be read")
def c23():
    tmp = tempfile.mkdtemp(prefix="h32-")
    open(os.path.join(tmp, "-s"), "w").write("5\n")
    ok = run(H, ["--cs", "--", "-s"], cwd=tmp)[1] == "0,10,1\n"
    ok &= run(H, ["--c"], "5\n", cwd=tmp)[1] == "0,10,1\n"              # --c is an abbreviation of --csv (-c is a short option)
    ok &= run(H, ["--h"], cwd=tmp)[1].startswith("usage: histo")
    ok &= run(H, ["--a"], "5\n", cwd=tmp)[0] == 0 and os.path.exists(os.path.join(tmp, "histo.audit"))
    ok &= run(H, ["-s", "-s"], cwd=tmp)[0] != 99                         # without --, "-s" is the option
    return ok


@claim(24, "it makes no network or process calls and writes no file except histo.audit with --audit (strace)")
def c24():
    tmp = tempfile.mkdtemp(prefix="h32-")
    open(os.path.join(tmp, "in"), "w").write("1\n2\n")
    log = os.path.join(tmp, "trace")
    sh(["strace", "-f", "-o", log, "-e", "trace=network,process,file", H, "in"], cwd=tmp, env={"PATH": os.environ["PATH"], "HOME": tmp})
    t = open(log).read()
    ok = not re.search(r"\b(socket|connect|clone|fork|vfork)\(", t) and not re.search(r'openat\(.*O_(WRONLY|RDWR|CREAT)', t)
    log2 = os.path.join(tmp, "trace2")
    sh(["strace", "-f", "-o", log2, "-e", "trace=openat", H, "--audit", "in"], cwd=tmp, env={"PATH": os.environ["PATH"], "HOME": tmp})
    t2 = open(log2).read()
    return ok and len(re.findall(r'openat\(AT_FDCWD, "histo.audit", O_WRONLY\|O_CREAT\|O_TRUNC', t2)) == 1


# ---------------------------------------------------------------------------------------------------------------- histo2
@claim(25, "histo2 differs in two ways: its buckets are (lo,hi] although printed [lo,hi) (10 lands in [0,10), 0 in [-10,0)); it looks for ~/.histo.conf before ./histo.conf")
def c25():
    ok = run(H2, ["--csv"], nums(0, 10, 20))[1] == "-10,0,1\n0,10,1\n10,20,1\n"
    ok &= run(H, ["--csv"], nums(0, 10, 20))[1] == "0,10,1\n10,20,1\n20,30,1\n"
    tmp = tempfile.mkdtemp(prefix="h32-")
    os.makedirs(os.path.join(tmp, "home"))
    open(os.path.join(tmp, "home", ".histo.conf"), "w").write("width=5\n")
    open(os.path.join(tmp, "histo.conf"), "w").write("width=50\n")
    ok &= run(H, ["--csv"], "7\n", cwd=tmp)[1] == "0,50,1\n"
    ok &= run(H2, ["--csv"], "7\n", cwd=tmp)[1] == "5,10,1\n"
    return ok


@claim(26, "the two programs are the same except in find_config and print_histogram (function-by-function comparison of the disassembly without addresses)")
def c26():
    s1, s2 = symbols(KEY), symbols(KEY2)
    diff = set()
    for n in PROGRAM:
        norm = lambda b, s: [(op, "" if op == "call" or op.startswith("j") else re.sub(r"\s*<.*?>|\s*#.*|\[rip\+0x[0-9a-f]+\]", "", args)) for _, op, args in disasm(b, *s[n])]
        if norm(KEY, s1) != norm(KEY2, s2):
            diff.add(n)
    # the other behaviour is identical on the whole battery of inputs
    ok = True
    for f in ("clean.txt", "mostly-bad.txt"):
        ok &= run(H, ["-s", "-q", os.path.join(DATA, f)])[:2] == run(H2, ["-s", "-q", os.path.join(DATA, f)])[:2]
    return diff == {"find_config", "print_histogram"} and ok, diff


# ---------------------------------------------------------------------------------------------------------------- report
def report_tags():
    text = open(os.path.join(HERE, "reference-report.md")).read()
    return text, set(re.findall(r"\[(C\d\d)\]", text))


def check_report():
    text, tags = report_tags()
    ok = tags == set(CLAIMS)
    print(("pass  " if ok else "FAIL  ") + f"report tags and registered claims agree ({len(tags)} tags, {len(CLAIMS)} claims)")
    if not ok:
        print("      only in report:", sorted(tags - set(CLAIMS)), " only in checker:", sorted(set(CLAIMS) - tags))
    syms = symbols(KEY)
    rows = {m.group(3): (int(m.group(1), 16), int(m.group(2))) for m in re.finditer(r"^\|\s*0x([0-9a-f]+)\s*\|\s*(\d+)\s*\|\s*`(\w+)`", text, re.M)}
    ok2 = {n: syms[n] for n in PROGRAM} == rows
    print(("pass  " if ok2 else "FAIL  ") + "the report's function table equals the symbol table of the answer key")
    if not ok2:
        print("      ", {n: (syms[n], rows.get(n)) for n in PROGRAM if syms[n] != rows.get(n)})
    # exercise answers cite only claims that exist
    cited = set()
    for f in os.listdir(HERE):
        if f.endswith(".md") and f != "reference-report.md":
            cited |= set(re.findall(r"\[(C\d\d)\]", open(os.path.join(HERE, f)).read()))
    ok3 = cited <= set(CLAIMS)
    print(("pass  " if ok3 else "FAIL  ") + f"the exercise answers cite only existing claims ({len(cited)} cited)")
    return ok and ok2 and ok3


def main():
    if "--list-claims" in sys.argv:
        print(f"{len(CLAIMS)} claims")
        return 0
    failed = 0
    if not os.path.exists(H):
        sys.exit("run `make` in the chapter directory first")
    for cid, (text, fn) in sorted(CLAIMS.items()):
        try:
            r = fn()
        except Exception as e:      # a crash is a failure with a message
            r = (False, repr(e))
        ok, detail = (r if isinstance(r, tuple) else (r, ""))
        print(("pass  " if ok else "FAIL  ") + f"[{cid}] {text}")
        if not ok:
            failed += 1
            print("      " + str(detail)[:400])
    if not check_report():
        failed += 1
    print("pass" if not failed else f"FAIL: {failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
