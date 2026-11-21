#!/usr/bin/env python3
"""check_ch09.py - check the Chapter 9 exercise answers against the programs. Run after `make` in chapters/09-dynamic-analysis-with-gdb."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "09-dynamic-analysis-with-gdb")
bad = 0


def sh(cmd):
    return subprocess.run(cmd, shell=True, cwd=CH, capture_output=True, text=True, timeout=300)


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


SC = "../08-static-analysis/samples/scores.txt"
# ex1
o = sh(f"./gdbb.sh gdb/s2-compare.gdb out/tally-stripped -q {SC}").stdout
check("by_score(grace 97, linus 78)" in o and "eax = -19  (the value returned)" in o, "ex1: the first comparison is grace 97 against linus 78 and returns -19")
# ex2
check("month_end" in sh("python3 -I whichfunc.py out/balance 0x4011a5").stdout, "ex2: 0x4011a5 is in month_end")
dis = sh("objdump -d -M intel --no-show-raw-insn out/balance --start-address=0x401189 --stop-address=0x4011a6").stdout
check("cmp    eax,0x7cf" in dis and "sub    eax,0x5" in dis, "ex2: the fee is 'balance < 2000: balance -= 5'")
# ex3
o = sh(f"./labserver.sh ./gdbb.sh {HERE}/ex3-bytes.gdb out/curl-stripped -s http://127.0.0.1:18087/hello.txt").stdout
check(re.search(r"0x02\s+0x00\s+0x46\s+0xa7\s+0x7f\s+0x00\s+0x00\s+0x01", o) is not None and 0x46a7 == 18087, "ex3: the bytes are 02 00 46 a7 7f 00 00 01: AF_INET, port 18087, 127.0.0.1")
# ex4
o = sh("./labserver.sh ./gdbb.sh gdb/s5-callback.gdb out/curl-stripped -s -o /dev/null http://127.0.0.1:18087/big.bin").stdout
sizes = [int(x) for x in re.findall(r", (\d+) bytes", o)]
check(sizes == [16384] * 6 + [1696] and sum(sizes) == 100000, "ex4: seven calls: six of 16384 bytes and one of 1696")
check("#define CURL_MAX_WRITE_SIZE 16384" in open(os.path.join(CH, "..", "..", "case-study", "src", "curl-8.23.0", "include", "curl", "curl.h")).read(),
      "ex4: CURL_MAX_WRITE_SIZE is 16384 in curl.h")
# ex5
o = sh(f"./gdbb.sh {HERE}/ex5-writes.gdb ../08-static-analysis/out/tally-stripped -q {SC} | cat").stdout
check("write calls: 1" in o, "ex5: one write call when the output is a pipe")
st = sh(f"strace -e trace=write ../08-static-analysis/out/tally-stripped -q {SC} 2>&1 >/dev/null | grep -c '^write('").stdout.strip()
check(st == "1", "ex5: strace agrees (one write)")
# ex6
o = sh("./gdbb.sh gdb/s7-hypotheses.gdb out/curl-stripped -V | grep -c 'already hit 1 time'").stdout.strip()
check(o == "3", "ex6: curl -V hits main, operate and the version printer once each")
# challenge
open(os.path.join(CH, "lab", "clean-status"), "w").write("Name:\tguard2\nTracerPid:\t0\n")
plain = sh("out/guard2-stripped")
dbg = sh("./gdbb.sh gdb/s9-detect.gdb out/guard2-stripped").stdout
done = sh(f"./gdbb.sh {HERE}/challenge-guard2.gdb out/guard2-stripped | grep -v -E '^Catchpoint|^warning|^[0-9]'").stdout
check(plain.stdout == "access code: 2718\n" and "debugger detected (proc)" in dbg and done.strip() == "access code: 2718",
      "challenge: guard2 prints its code on its own, detects GDB (proc check) and prints it again after the bypass")
imp = sh("python3 -I ../08-static-analysis/imports.py out/guard2-stripped").stdout
check(re.search(r"processes\s+.*ptrace", imp) is not None, "challenge: the imports show ptrace")
check("/proc/self/status" in sh("strings -a out/guard2-stripped").stdout and "TracerPid:" in sh("strings -a out/guard2-stripped").stdout, "challenge: the strings name the second check")
# doc
doc = "catch syscall group:network\nrun\nprintf \"first network syscall: number %d, family %d\\n\", $orig_rax, $rdi\nkill\n"
open("/tmp/ch08-doc.gdb", "w").write(doc)
o = sh("./labserver.sh ./gdbb.sh /tmp/ch08-doc.gdb out/curl-stripped -s http://127.0.0.1:18087/hello.txt").stdout
check("first network syscall: number 41, family 1" in o and "__GI_socket" in o, "doc: the first network syscall is socket (41), family 1 (AF_UNIX), made inside the C library")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
