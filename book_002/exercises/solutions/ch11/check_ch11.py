#!/usr/bin/env python3
"""check_ch11.py - re-derive every solution of Chapter 11 (run `make` in the chapter first)."""
import contextlib, io, os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "11-recovering-functions-and-interfaces")
os.chdir(CH)
sys.path.insert(0, CH)
sys.path.insert(0, os.path.join(CH, "..", "10-following-data-through-a-program"))
import curlkey
import sigguess

bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, **kw):
    r = subprocess.run(list(cmd), capture_output=True, text=True, timeout=600, **kw)
    return r.stdout + r.stderr


py = lambda *a: run(sys.executable, "-I", *a)
CURL = curlkey.STRIPPED
dis = lambda lo, hi, binary=CURL: run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={lo:#x}", f"--stop-address={hi:#x}", binary)

# ex1: which clues cover which functions ---------------------------------------------------------------------------------
sys.argv = ["funcbounds.py"]
ns = {"__file__": os.path.join(CH, "funcbounds.py")}
with contextlib.redirect_stdout(io.StringIO()):
    exec(open(os.path.join(CH, "funcbounds.py")).read().split("missed = sorted")[0], ns)
rows = {}
for name in ("curl_url_set", "tool_write_cb", "Curl_http_done"):
    a = curlkey.by_name(name)[0]
    rows[name] = (a in ns["calls"], a in ns["endbr"], a in ns["leas"], a in ns["relative"])
check(rows == {"curl_url_set": (True, True, False, False), "tool_write_cb": (False, True, True, False), "Curl_http_done": (False, True, False, True)},
      "ex1: curl_url_set = calls + endbr64; tool_write_cb = endbr64 + lea; Curl_http_done = endbr64 + relocation")

# ex2: the file protocol --------------------------------------------------------------------------------------------------
out = py("ptrtable.py", "find", "file")
check("slot 0xbd780 (.data.rel.ro); the next slot holds 0xbd3c0  .data.rel.ro: Curl_protocol_file" in out, "ex2: the scheme entry of 'file' is 0xbd780 and points at Curl_protocol_file (0xbd3c0)")
out = py("ptrtable.py", "dump", "0xbd3c0", "17")
filled = [int(m.group(1)) for m in re.finditer(r"\[\s*(\d+)\]\s+\+0x\w+\s+0x", out)]
check(filled == [0, 1, 2, 4, 11] and "file_do" in out and out.count("NULL") == 12, "ex2: 17 slots, 5 filled (0, 1, 2, 4, 11), slot 1 is file_do")

# ex3: the call sites ------------------------------------------------------------------------------------------------------
out = py(os.path.join(HERE, "ex3-callsites.py"))
check(out.startswith("45 direct calls of curl_url_set, in 16 functions:") and "config2setopts" in out and "Curl_http_follow" in out, "ex3: 45 direct calls in 16 functions")
check("curl_url_set                 at 0x553e0: direct calls: yes; address loaded by nobody" in py("addrtaken.py", "curl_url_set").replace("curl_url_set        ", "curl_url_set                 ") or "address loaded by nobody" in py("addrtaken.py", "curl_url_set"),
      "ex3: curl_url_set's address is never taken")

# ex4: the chain -----------------------------------------------------------------------------------------------------------
for expr, field, off in (("struct Curl_easy", "struct connectdata *conn;", 16), ("struct connectdata", "const struct Curl_scheme *scheme;", 64),
                         ("struct Curl_scheme", "const struct Curl_protocol *run;", 8)):
    t = run("gdb", "-batch", "-ex", "set debuginfod enabled off", "-ex", f"ptype /o {expr}", curlkey.SYM)
    check(re.search(rf"/\*\s+{off}\s+\|\s+8 \*/\s+{re.escape(field)}", t) is not None, f"ex4: {expr} has `{field}` at offset {off}")
t = run("gdb", "-batch", "-ex", "set debuginfod enabled off", "-ex", "ptype /o struct Curl_protocol", curlkey.SYM)
check(re.search(r"/\*\s+8\s+\|\s+8 \*/\s+CURLcode \(\*do_it\)\(struct Curl_easy \*, _Bool \*\);", t) is not None, "ex4: Curl_protocol has do_it(struct Curl_easy *, bool *) at offset 8")

# ex5: Curl_http_done ------------------------------------------------------------------------------------------------------
body = dis(0x76390, 0x76470)
check(all(t in body for t in ("mov    r13d,edx", "mov    ebp,esi", "mov    rbx,rdi", "test   ebp,ebp", "test   r13b,r13b", "mov    eax,ebp")), "ex5: the three copies, test ebp,ebp, test r13b,r13b and mov eax,ebp are in the code")
g = sigguess.describe(CURL, 0x76390, 0xE0)
check(g.startswith("0x76390: 3 argument(s): 64-bit integer or pointer, 32-bit integer, 32-bit integer; returns a 32-bit integer"), "ex5: sigguess says three arguments (pointer, 32-bit, 32-bit) and a 32-bit result: the bool shows only in r13b")

# ex6: the swapped pair --------------------------------------------------------------------------------------------------
out = py("sigmatch.py", "out/static_b_key", "out/static_a", "out/static_a_key")
check("matched:   882 candidates" in out and "882 of 882" in out and "1079 function candidates" in out and "1332 functions with symbols, 907 distinct" in out, "ex6: the swapped pair matches the same 882 (1079 candidates, reference of 1332 functions)")

# challenge ---------------------------------------------------------------------------------------------------------------
sys.path.insert(0, CH)
nm = {}
for l in run("nm", "-S", "out/challenge_key").splitlines():
    p = l.split()
    if len(p) == 4 and p[2] in "tT":
        nm[p[3]] = (int(p[0], 16), int(p[1], 16))
d = lambda n: dis(nm[n][0], nm[n][0] + nm[n][1], "out/challenge_key")
check(d("make_big").splitlines()[7].split("\t")[1].strip() == "mov    rax,rdi" and "QWORD PTR [rdi+0x10]" in d("make_big"), "challenge: make_big begins with mov rax,rdi and stores through [rdi], [rdi+8], [rdi+0x10]")
lg = d("logf_like")
check(all(t in lg for t in ("mov    QWORD PTR [rsp+0x68],rsi", "mov    QWORD PTR [rsp+0x70],rdx", "mov    QWORD PTR [rsp+0x78],rcx", "mov    QWORD PTR [rsp+0x80],r8", "test   al,al", "mov    r8,rdi", "__vsnprintf_chk")),
      "challenge: logf_like spills rsi, rdx, rcx, r8, r9, tests al, and passes rdi on as r8 to __vsnprintf_chk")
check("mulss" in d("half") and "cmovle" in d("clamp") and "cmovge" in d("clamp") and "test   rsi,rsi" in d("checksum8") and "add    rdi,rsi" in d("checksum8"), "challenge: half uses mulss, clamp cmovle/cmovge, checksum8 test rsi,rsi and add rdi,rsi")
a1 = sigguess.describe("out/challenge", nm["make_big"][0], nm["make_big"][1])
a2 = sigguess.analyse("out/challenge", nm["logf_like"][0], nm["logf_like"][1])
check(a1.startswith(f"{nm['make_big'][0]:#x}: 2 argument(s)") and "returns void" in a1, "challenge: the guesser says make_big has 2 arguments and returns void (both wrong at the source level)")
check(len(a2[0]) == 14, "challenge: the guesser says logf_like has 14 arguments (six spilled registers and eight vector ones)")
ev, calls = sigguess.caller_evidence("out/challenge", nm["checksum8"][0])
check(ev == {"al": 1} and calls == 1, "challenge: the caller of checksum8 reads al")
# the recovered header, by kind, at the ABI level
sys.argv = ["x"]
ns2 = {"__name__": "ch", "__file__": os.path.join(CH, "compare_header.py")}
src = open(os.path.join(CH, "compare_header.py")).read().split("real_files = {")[0]
exec(src, ns2)
hdr = open(os.path.join(HERE, "recovered_challenge.h")).read()
expect = {"make_big": ("pointer", ["pointer", "32-bit"]), "logf_like": ("32-bit", ["pointer"]), "half": ("float", ["float"]), "clamp": ("32-bit", ["32-bit"] * 3),
          "checksum8": ("byte", ["pointer", "64-bit"]), "swap_pair": ("void", ["pointer"])}
good = sum(ns2["parse_prototype"](hdr, n) == (r, a) for n, (r, a) in expect.items() if n != "logf_like")
lf = ns2["parse_prototype"](re.sub(r",\s*\.\.\.", "", hdr), "logf_like")
check(good == 5 and lf == ("32-bit", ["pointer"]), "challenge: recovered_challenge.h has the expected kinds for all six prototypes (logf_like's `...` aside)")
check(py("-c", "print(1)").strip() == "1", "python -I works")

# doc ------------------------------------------------------------------------------------------------------------------------
with tempfile.TemporaryDirectory() as t:
    run("gcc", "-O1", "-S", "-masm=intel", "-fno-asynchronous-unwind-tables", "-fcf-protection=none", "-o", os.path.join(t, "doc.s"), os.path.join(HERE, "doc-sret.c"))
    s = open(os.path.join(t, "doc.s")).read()
    make = s[s.index("make:"):].split("\n")
    first = next(l.strip() for l in make[1:] if l.strip() and not l.strip().startswith("."))
    main = s[s.index("main:"):]
    call = main.index("call\tprintf") if "call\tprintf" in main else main.index("call\t__printf_chk")
    before = main[:call].strip().split("\n")[-1].strip()
    check(first == "mov\trax, rdi" and before == "mov\teax, 1", f"doc: make begins with `{first}` and main loads `{before}` just before the printf call")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
