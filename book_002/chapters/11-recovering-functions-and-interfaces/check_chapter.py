#!/usr/bin/env python3
"""check_chapter.py - everything Chapter 11 claims that the prose check does not pin: the recovered facts, scored against the
answer key, and the Ghidra experiments. Run `make` first."""
import os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "10-following-data-through-a-program"))
import curlkey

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

# 1. function boundaries ---------------------------------------------------------------------------------------------
out = py("funcbounds.py", "--ghidra")
nums = {}
for line in out.splitlines():
    m = re.match(r"(.*?)\s+found\s+(\d+)\s+right\s+(\d+)", line)
    if m:
        nums[m.group(1).strip()] = (int(m.group(2)), int(m.group(3)))
check("the answer key: 1444 function symbols" in out.replace(" in .text", "").replace("(0xdd80-0x8d4ae)", "").strip() or "1444 function symbols" in out, "funcbounds: the key has 1444 function symbols in .text")
check(nums["1. direct call targets"] == (1010, 1010) and nums["3. addresses loaded with lea [rip+X]"] == (63, 63) and nums["4. pointers stored in data (relocations)"] == (181, 181),
      "funcbounds: 1010 call targets, 63 lea targets, 181 data pointers, all right")
check(nums["2. endbr64 (the CET marker at a function's start)"] == (1161, 1160), "funcbounds: endbr64 finds 1161, 1160 right (the error is the setjmp return point 0x5ad41)")
check(nums["1 + 2 + 3 + 4"] == (1381, 1380) and nums["5. jumps that leave their function"] == (158, 152) and nums["1 + 2 + 3 + 4 + 5"] == (1401, 1394),
      "funcbounds: 1+2+3+4 = 1381/1380, clue 5 = 158/152, all five = 1401/1394")
check(nums["Ghidra's automatic analysis"] == (1039, 1034), "funcbounds: Ghidra's default analysis finds 1039 in .text, 1034 right")
check("0x5ad41" in out and "missed by all five: 50" in out, "funcbounds: 50 weak stubs are missed by all five; 0x5ad41 is among the false positives")
a = curlkey.func_at(0x5ad41)
check(a and a[0].startswith("resolv_alarm_timeout") and "call   dcd0 <__sigsetjmp@plt>" in run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", "--start-address=0x5ad3c", "--stop-address=0x5ad45", curlkey.SYM),
      "0x5ad41 follows a call to __sigsetjmp inside resolv_alarm_timeout.constprop.0 (it carries endbr64)")

# 2. prototypes --------------------------------------------------------------------------------------------------------
out = py("sigtable.py")
check("13 of 13 argument lists and 13 of 13 results" in out, "sigtable: iface, 13 of 13 argument lists and 13 of 13 results")
out = py("sigtable.py", "--curl")
check("14 of 15 argument lists and 15 of 15 results" in out and re.search(r"curl_version_info\s+WRONG\s+right", out), "sigtable --curl: 14 of 15 argument lists, 15 of 15 results; the miss is curl_version_info")
src = open(os.path.join(HERE, "..", "..", "case-study", "src", "curl-8.23.0", "lib", "version.c")).read()
check("(void)stamp;" in src, "curl_version_info ignores its argument: the source says (void)stamp;")
import sigguess
ev, calls = sigguess.caller_evidence(CURL, curlkey.by_name("curl_url_cleanup")[0])
check(calls == 32 and ev == {"eax": 1}, "curl_url_cleanup: 32 direct calls, one of which reads eax (the majority rule is needed)")

# 3. curl_url_set, Chapter 11 §11.4 ------------------------------------------------------------------------------------
dis = run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", "--start-address=0x55408", "--stop-address=0x55464", CURL)
check(all(t in dis for t in ("test   rdi,rdi", "mov    r12d,esi", "mov    r14,rdx", "test   rdx,rdx", "call   d870", "cmp    rax,0x7a1200", "shr    al,0x7", "cmp    r12d,0xa", "notrack jmp rax")),
      "curl_url_set's opening: null checks on rdi and rdx, strlen, the 8,000,000 limit, shr al,7, cmp esi,10 and a jump table")
check("(void)" not in dis and "undefined8 FUN_001553e0(undefined1 (*param_1) [16],int param_2,byte *param_3,uint param_4)" in run("./gh.sh", "run", "curl_stripped", "ReTrySignature", "0x1553e0", "-", "2"),
      "Ghidra's own signature for curl_url_set: undefined8 FUN_001553e0(undefined1 (*param_1) [16],int param_2,byte *param_3,uint param_4)")
r = run("./gh.sh", "run", "curl_stripped", "ReTrySignature", "0x1553e0", "int curl_url_set(void *handle, int part, char *text, uint flags)", "3")
check("int curl_url_set(void *handle,int part,char *text,uint flags)" in r, "ReTrySignature applies the recovered prototype in memory")
disc = run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", "--start-address=0xe218", "--stop-address=0xe222", CURL)
check("call   553e0" in disc and "test   eax,eax" in disc, "the caller of curl_url_set tests eax against zero")

# 4. callbacks ------------------------------------------------------------------------------------------------------------
out = py("addrtaken.py", "tool_write_cb", "tool_read_cb", "tool_progress_cb", "Curl_http", "curl_url_set")
check("63 text addresses" in out and "63 of them are function starts" in out and "61 of those functions are never" in out, "addrtaken: 63 lea targets, all function starts, 61 never called directly")
check(len(re.findall(r"loaded by config2setopts\+0x(?:24b|281|b5d)", out)) == 3, "the three tool callbacks are loaded by config2setopts at +0x24b, +0x281, +0xb5d")
check("Curl_http          at 0x744d0: direct calls: no; address loaded by nobody" in out, "Curl_http: no direct call and no lea")
r = run("./gh.sh", "run", "curl_stripped", "ReTryCreate", "0x113350", "3")
check("no function yet; created, 394 bytes" in r, "ReTryCreate: Ghidra had no function at the callback; it creates one of 394 bytes (the symbol build says 410)")
check(curlkey.by_name("tool_write_cb")[1] == 410, "the symbol build says tool_write_cb is 410 bytes")
doc = open(os.path.join(HERE, "..", "..", "case-study", "src", "curl-8.23.0", "docs", "libcurl", "opts", "CURLOPT_WRITEFUNCTION.md")).read()
check("size_t write_callback(char *ptr, size_t size, size_t nmemb, void *userdata);" in doc, "the CURLOPT_WRITEFUNCTION manual gives the callback's prototype")

# 5. tables ---------------------------------------------------------------------------------------------------------------
out = py("ptrtable.py", "find", "http")
check(re.search(r"slot 0xbd740 .*Curl_protocol_http", out) and out.count("slot 0x") == 5, "ptrtable find http: five slots, 0xbd740 is followed by Curl_protocol_http")
out = py("ptrtable.py", "dump", "0xbd460", "17")
filled = [int(m.group(1)) for m in re.finditer(r"\[\s*(\d+)\]\s+\+0x\w+\s+0x", out)]
check(filled == [0, 1, 2, 8, 10, 12, 13, 16] and "Curl_http\n" in out, "Curl_protocol_http: slots 0, 1, 2, 8, 10, 12, 13, 16 are functions, slot 1 is Curl_http")
out = py("ptrtable.py", "dump", "0xbd740", "5")
check("0x5000012080" in out, "Curl_scheme_http: the last slot packs flags 0x12080 and the port 0x50")
check(0x5000012080 & 0xFFFFFFFF == 0x12080 and (0x5000012080 >> 32) & 0xFFFF == 80, "0x5000012080 = flags 0x12080 + port 80")
out = py("ptrtable.py", "callers", "8")
check(out.startswith("13 call sites") and "hash_elem_clear_ptr" in out, "ptrtable callers 8: 13 call sites, none of them the do_it call")
dis = run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", "--start-address=0x3b0b0", "--stop-address=0x3b0d8", CURL)
chain = re.findall(r"mov    rax,QWORD PTR \[r(?:bx|ax)\+0x([0-9a-f]+)\]", dis)
check(chain == ["10", "40", "8", "8"] and "call   rax" in run("objdump", "-d", "-M", "intel", "--no-show-raw-insn", "--start-address=0x3b0d6", "--stop-address=0x3b0d8", CURL),
      "multi_runsingle: rax = [[[[rbx+0x10]+0x40]+0x8]+0x8]; call rax")
fn = curlkey.func_at(0x3B0D6)
check(fn[0] == "multi_runsingle" and fn[2] == 0x706, "0x3b0d6 is multi_runsingle + 0x706 (the return address, +0x708, is in the Chapter 10 trace)")
for expr, off in (("struct Curl_easy", 16), ("struct connectdata", 64), ("struct Curl_scheme", 8), ("struct Curl_protocol", 8)):
    t = run("gdb", "-batch", "-ex", "set debuginfod enabled off", "-ex", f"ptype /o {expr}", curlkey.SYM)
    check(re.search(rf"/\*\s+{off}\s+\|\s+8 \*/", t) is not None, f"gdb ptype /o {expr}: a pointer-sized field at offset {off}")
t = run("gdb", "-batch", "-ex", "set debuginfod enabled off", "-ex", "ptype /o struct Curl_scheme", curlkey.SYM)
check("total size (bytes):   40" in t and "2-byte padding" in t, "struct Curl_scheme is 40 bytes with 2 bytes of padding")

# 6. libraries ---------------------------------------------------------------------------------------------------------
out = py("sigmatch.py", "out/static_a_key", "out/static_b", "out/static_b_key")
check("1083 function candidates" in out and "matched:   882 candidates" in out and "882 of 882 matches have the right name" in out and "179 of them" in out,
      "sigmatch: 1083 candidates, 882 matched, 882 of 882 right, 179 ambiguous")
out = py("sigmatch.py", "out/static_b_key", "out/static_a", "out/static_a_key")
check("matched:   882 candidates" in out and "882 of 882" in out and "1079 function candidates" in out, "sigmatch swapped: 882 of 882 again, 1079 candidates")
fid = sorted(f for f in os.listdir(os.path.join(os.environ.get("GHIDRA_INSTALL_DIR", "/stuff/tools/ghidra"), "Ghidra", "Features", "FunctionID", "data")) if f.endswith(".fidbf"))
check(len(fid) == 10 and all(f.startswith("vs") for f in fid), "Ghidra ships ten Function ID databases, all of them for Visual Studio runtimes: " + ", ".join(fid[:3]) + ", ...")

# 7. the header -------------------------------------------------------------------------------------------------------------
out = py("compare_header.py")
check("6 of 6 recovered prototypes have the same kinds as curl's own" in out and "8 of 8 recovered slots have the same argument and result kinds" in out, "compare_header: 6 of 6 prototypes and 8 of 8 table slots agree by kind")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
