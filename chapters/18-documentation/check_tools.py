# check_tools.py - syscallinfo.py and bytes.sh against known answers, and Appendix D against the system header.
import re, subprocess, sys
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1
def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout

cases = {
    "write": (1, ["rdi = int fd", "rsi = const void buf[count]", "rdx = size_t count"]),
    "read": (0, ["rdi = int fd", "rsi = void buf[count]", "rdx = size_t count"]),
    "open": (2, ["rdi = const char *path", "rsi = int flags", "rdx = mode_t mode"]),
    "lseek": (8, ["rdi = int fd", "rsi = off_t offset", "rdx = int whence"]),
    "mmap": (9, ["rdi = void addr[length]", "rsi = size_t length", "rdx = int prot", "r10 = int flags", "r8  = int fd", "r9  = off_t offset"]),
    "exit": (60, ["rdi = int status"]),
    "getrandom": (318, ["rdi = void buf[size]", "rsi = size_t size", "rdx = unsigned int flags"]),
}
for name, (number, regs) in cases.items():
    out = run("python3", "-I", "syscallinfo.py", name)
    check(f"system call number {number}   (mov eax, {number})" in out and all(r in out for r in regs), f"syscallinfo.py {name}: number {number} and the argument registers", out)

# Appendix D lists system calls with their numbers: the tool must agree with every row (documentation checked against documentation)
rows = re.findall(r"^\| (\d+) \| `(\w+)` \|", open("../../appendices/D-system-calls-and-man-pages.md").read(), re.M)
bad = [(n, name) for n, name in rows if f"system call number {n}  " not in run("python3", "-I", "syscallinfo.py", name)]
check(len(rows) >= 15 and not bad, f"Appendix D: all {len(rows)} system call numbers agree with the kernel header", str(bad))
check("no __NR_" in subprocess.run(["python3", "-I", "syscallinfo.py", "nonesuch"], capture_output=True, text=True).stderr, "syscallinfo.py: an unknown name is reported, not guessed")

b = lambda *a: run("./bytes.sh", *a)
for insn, hexbytes in [("add rax, rbx", "48 01 d8"), ("syscall", "0f 05"), ("int3", "cc"), ("ud2", "0f 0b"), ("xor edi, edi", "31 ff"),
                       ("mov eax, 1", "b8 01 00 00 00"), ("mov rax, 1", "48 c7 c0 01 00 00 00")]:
    check(b(insn).strip().endswith("-> " + hexbytes), f"bytes.sh '{insn}' -> {hexbytes}", b(insn))
check("add rax, rbx" in b("--dis", "48", "01", "d8"), "bytes.sh --dis 48 01 d8 -> add rax, rbx")
check("invalid instruction mnemonic" in b("mvo rax, 1"), "bytes.sh: an invalid instruction shows the assembler's error")
sys.exit(1 if fail else 0)
