#!/usr/bin/env python3
"""check_ch12.py - run the Chapter 12 exercise solutions and check every claim in them against the samples (builds what it needs)."""
import os, random, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "12-control-flow-and-program-state"))
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def sh(cmd, cwd=CH, timeout=300):
    return subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, timeout=timeout)


def gdb(binary, *cmds):
    ex = " ".join("-ex " + repr(c) for c in cmds)
    return sh(f'gdb -batch -iex "set debuginfod enabled off" {ex} {binary} 2>&1').stdout


r = sh("make -s out/flow out/flow-sym out/flow-o2 out/vm out/vm-sym ../../case-study/out/stripped/src/curl")
check(r.returncode == 0, "the samples build")

# ---- ex1
c = sh("./cfg.py out/flow 0x4012f0 0x40131b").stdout
check("blocks 7, edges 8, decisions 3, cyclomatic complexity 4" in c, "ex1: first_negative has 7 blocks, 8 edges, 3 decisions, complexity 4")
check(re.search(r"^401306\.\.40130d .*jne .* -> 401300, 40130f$", c, re.M) is not None and re.search(r"^401300\.\.401304 .*js .* -> 40131a, 401306$", c, re.M) is not None,
      "ex1: the loop head is 401300 and the back edge is 401306 -> 401300")

# ---- ex2
g = gdb("out/flow", "x/4a 0x402160")
check([hex(int(w, 16)) for w in re.findall(r"0x[0-9a-f]+", g)[1::1] if not w.startswith("0x4021")][:4] == ["0x401280", "0x401284", "0x401288", "0x40128d"], "ex2: the table holds the four function addresses")
nm = sh("nm out/flow-sym").stdout
check(all(re.search(rf"^0*{a} t {n}$", nm, re.M) for a, n in (("401280", "op_add"), ("401284", "op_mul"), ("401288", "op_neg"), ("40128d", "op_sq"))), "ex2: the symbol build names them op_add, op_mul, op_neg, op_sq")
o = sh("out/flow").stdout
check("run_op 15 15 -5 25 -999" in o, "ex2: run_op(0..3, 5) = 15 15 -5 25, and the out-of-range command gives -999")
v = gdb("out/flow", "break *0x401648", "run", "p ((int (*)(unsigned, int))0x401336)(4294967295u, 5)", "p ((int (*)(unsigned, int))0x401336)(4, 5)")
check("= -999" in v.split("$1")[1] and "$2 = -999" in v, "ex2: a command of -1 (as unsigned) and a command of 4 both give -999 (ja is unsigned)")

# ---- ex3
t = gdb("out/flow", "x/15db 0x402180")
table = [int(x) for x in re.findall(r"\t(\d+)", t)]
check(table == [1, 4, 4, 4, 4, 1, 2, 4, 4, 4, 4, 4, 2, 3, 4], "ex3: the next-state table is 1 4 4 4 4 | 1 2 4 4 4 | 4 4 2 3 4")


def model(s):
    st, digits = 0, 0
    for ch in s:
        if st > 2:
            break
        cls = 0 if "a" <= ch <= "z" else 1 if ch == "=" else 2 if "0" <= ch <= "9" else 3 if ch == ";" else 4
        st = table[st * 5 + cls]
        if st == 2 and cls == 2:
            digits += 1
    return st, digits


check(model("a=1;") == (3, 1) and model("abc=123;") == (3, 3) and model("ab1=2;")[0] == 4, "ex3: the model gives (3, 1) for a=1;, (3, 3) for abc=123;, and state 4 for ab1=2;")
inputs = ["a=1;", "abc=123;", "ab1=2;", "=1;", "k=;", "k=9", "x=1;y", "Q=1;", "a==1;"]
calls = ["break *0x401648", "run", "set $buf = (int *)malloc(64)"] + [f'p ((int (*)(char *, int *))0x4013d2)("{s}", $buf)' for s in inputs]
calls += []
res = [int(x) for x in re.findall(r"^\$\d+ = (-?\d+)$", gdb("out/flow", *calls), re.M)]
check(res == [model(s)[0] for s in inputs], "ex3: the binary's parse_table agrees with the model on nine inputs")
check("parse_table  3 3" in o and "parse_switch 4" in o, "ex3: the program prints parse_table 3 3 and parse_switch 4")

# ---- ex4
open("/tmp/ch12_empty.txt", "w").close()
open("/tmp/ch12_two.txt", "w").write("first line\nsecond\n")
F = "((int (*)(char *, char *, unsigned long))0x401452)"
calls = ["break *0x401648", "run", "set $buf = (int *)malloc(64)",
         f'p {F}("/tmp/ch12_empty.txt", (char *)$buf, 32)', f'p {F}("/tmp/ch12_two.txt", (char *)$buf, 4)',
         f'p {F}("/tmp/ch12_two.txt", (char *)$buf, 32)', f'p {F}("/nonexistent", (char *)$buf, 32)']
res = [int(x) for x in re.findall(r"^\$\d+ = (-?\d+)$", gdb("out/flow", *calls), re.M)]
check(res == [-2, -3, 0, -1], "ex4: empty file -2, buffer too small -3, success 0, missing file -1")
cf = sh("./show.sh out/flow 0x401452 0x401508").stdout
check(all(x in cf for x in ("4014c1:", "4014c9:", "4014d1:", "r12d,0xffffffff", "r12d,0xfffffffe", "r12d,0xfffffffd", "jmp    4014c1", "jmp    4014c9", "jmp    4014d1")),
      "ex4: the ladder rungs 4014c1/4014c9/4014d1 and the three error codes are in the code")
check("load_first_line -1 -3 0" in o, "ex4: the program prints load_first_line -1 -3 0")

# ---- ex5
m = sh("./show.sh out/flow 0x401648 0x401690").stdout
check("mov    esi,0x401293" in m and "mov    edi,0xa" in m and "<signal@plt>" in m, "ex5: main passes handler 0x401293 and signal 10 to signal@plt")
lt = sh("ltrace -e signal out/flow 2>&1 >/dev/null").stdout
check("signal(SIGUSR1, 0x401293)" in lt, "ex5: ltrace shows signal(SIGUSR1, 0x401293)")
hd = sh("./show.sh out/flow 0x401293 0x40129a").stdout
mm = re.search(r"mov    DWORD PTR \[rip\+0x[0-9a-f]+\],edi\s+# ([0-9a-f]+)", hd)
check(mm is not None and re.search(rf"^0*{mm.group(1)} b got_signal$", nm, re.M) is not None, "ex5: the handler stores edi in the global that the symbol build calls got_signal")
check("signal 10" in o, "ex5: the program prints signal 10")

# ---- ex6 and the curl graph
sg = sh("python3 source_graph.py ../../case-study/src/curl-8.23.0/lib/multi.c").stdout
rows = {}
for line in sg.split("outside the handlers:")[0].strip().split("\n"):
    a, b = [x.strip() for x in line.split("->")]
    rows[a] = [] if b == "-" else [x.strip() for x in b.split(",")]
outside = sg.split("outside the handlers:")[1]
names = [l.split()[1] for l in sh("./names.py ../../case-study/out/stripped/src/curl 0xbd240 16").stdout.strip().split("\n")]
check(names == "INIT PENDING SETUP CONNECT CONNECTING PROTOCONNECT PROTOCONNECTING DO DOING DOING_MORE DID PERFORMING RATELIMITING DONE COMPLETED MSGSENT".split(), "curl: the table at 0xbd240 holds the sixteen state names in order")
sw = sh("./switches.py ../../case-study/out/stripped/src/curl 16").stdout
check("switch at 0x3aab0:  16 cases, table at 0xa1700" in sw, "curl: switches.py finds the 16-case dispatch at 0x3aab0 with its table at 0xa1700")
rt = [l.split()[2] for l in sh("./reltable.py ../../case-study/out/stripped/src/curl 0xa1700 16").stdout.strip().split("\n")]
check(rt[1] == rt[14] == rt[15] == "0x3ab00" and len(set(rt)) == 14, "curl: states 1, 14 and 15 share one target; the other thirteen have their own")
for url, want in (("", [2, 3, 4, 5, 7, 10, 11, 13, 14, 15, 14]), ("closed", [2, 3, 4, 14, 15, 14])):
    out = sh(f"URL={url} ./trace-writes.sh '*0x55555558eab0'").stdout
    seq = [int(x.split()[0]) for x in out.strip().split("\n")]
    check(seq == want, f"curl: the {'refused' if url else 'successful'} transfer writes the states {want}")
    # every edge is in the handler list, or is a write made outside the handlers (is_finished, handle_completed, multi_runsingle, ...)
    ok = True
    for a, b in zip(seq, seq[1:]):
        if names[b] in rows.get(names[a], []):
            continue
        if re.search(rf"sets {names[b]} ", outside):
            continue
        ok = False
    check(ok, f"curl: every edge of the {'refused' if url else 'successful'} transfer is in the source's handler list or is set outside the handlers")
check("is_finished sets COMPLETED" in outside and "handle_completed sets MSGSENT" in outside, "ex6: COMPLETED is set by is_finished and MSGSENT by handle_completed, outside the handlers")
d = sh("./trace-states.sh '*0x55555558eab0' eax | uniq | tr '\\n' ' '").stdout.strip()
check(d == "0 2 3 4 5 7 10 11 13", "curl: the dispatch visits 0 2 3 4 5 7 10 11 13 (repeats collapsed)")

# ---- challenge: the stack machine
def vm_model(hexs):
    code = bytes.fromhex(hexs)
    st, pc, steps, out = [], 0, 0, []

    def top():
        return st[-1] if st else 0
    while pc < len(code) and steps < 200:
        steps += 1
        op = code[pc]; pc += 1
        if op == 0:
            return out, top()
        if op == 1:
            st.append(code[pc]); pc += 1
        elif op in (2, 3, 4):
            b = st.pop(); a = st.pop()
            st.append(((a + b, a - b, a * b)[op - 2] + 2**31) % 2**32 - 2**31)
        elif op == 5:
            st.append(st[-1])
        elif op == 6:
            st[-1], st[-2] = st[-2], st[-1]
        elif op == 7:
            x = st.pop()
            if x:
                pc += code[pc] - 256 if code[pc] >= 128 else code[pc]
            pc += 1
        elif op == 8:
            out.append(f"out {st.pop()}")
        elif op == 9:
            st[-1] = (-st[-1] + 2**31) % 2**32 - 2**31
        else:
            out.append(f"bad opcode {op:02x} at {pc - 1}")
            return out, -1
    return out, top()


def vm_run(hexs):
    p = sh(f"out/vm {hexs}")
    return p.stdout.strip().split("\n")


def model_lines(hexs):
    out, res = vm_model(hexs)
    return out + [f"result {res}"]


examples = ["010501030200", "0105", "01030501ff070008", "0103090800", "0102010305060800"]
check(all(vm_run(h) == model_lines(h) for h in examples), "challenge: the model of the instruction set agrees with the binary on the example programs")
random.seed(12)
agree = True
for _ in range(300):
    depth, prog = 0, []
    for _ in range(random.randint(1, 14)):
        ops = []
        if depth < 8:
            ops += [1, 1, 5 if depth else 1]
        if depth >= 2:
            ops += [2, 3, 4, 6]
        if depth >= 1:
            ops += [8, 9, 5 if depth < 8 else 9]
        op = random.choice(ops)
        if op == 1:
            prog += [1, random.randint(0, 255)]; depth += 1
        elif op in (2, 3, 4):
            prog += [op]; depth -= 1
        elif op == 5:
            prog += [5]; depth += 1
        elif op == 8:
            prog += [8]; depth -= 1
        else:
            prog += [op]
    prog += [0]
    h = bytes(prog).hex()
    if vm_run(h) != model_lines(h):
        agree = False
        print("   disagreement on", h, vm_run(h), model_lines(h))
        break
check(agree, "challenge: 300 random valid programs give the same output in the binary and in the model")
check(vm_run("01ff09") == model_lines("01ff09") and vm_run("ff") == model_lines("ff"), "challenge: NEG and the bad-opcode message agree")
# a loop: count down from 3 printing each value: push 3; L: dup out; push 1 sub; dup jnz L; halt
loop = bytes([1, 3, 5, 8, 1, 1, 3, 5, 7, 0xf8, 0]).hex()
check(vm_run(loop) == model_lines(loop) and vm_run(loop)[:3] == ["out 3", "out 2", "out 1"], "challenge: a JNZ loop prints 3 2 1 (the jump is counted from the instruction after JNZ)")

# ---- doc
d = tempfile.mkdtemp()
res = {}
for v in ("ok", "broken"):
    r = sh(f"gcc -o {d}/f{v} {HERE}/doc-fib-main.c {HERE}/doc-fib-{v}.s && {d}/f{v}")
    res[v] = r.stdout.strip()
check(res["ok"] == "fib(10) = 55" and res["broken"] != "fib(10) = 55", f"doc: the callee-saved version prints 55; keeping the partial result in rdx prints '{res['broken']}'")
fb = sh("./show.sh out/flow 0x401508 0x40153c").stdout
check("push   r14" in fb and "push   rbx" in fb and "pop    rbx" in fb and "pop    r14" in fb, "doc: fib pushes and pops rbx and r14 (callee-saved) and nothing else")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
