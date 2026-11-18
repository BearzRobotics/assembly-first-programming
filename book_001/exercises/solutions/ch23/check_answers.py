# check_answers.py - re-derive, from the documentation on THIS machine, every answer in the Chapter 23 exercises
# that can be looked up locally. (Answers taken from the Intel manual, which is not installed, are recorded in the
# solutions table with the entry they came from.)
import re, subprocess, sys
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1
def sh(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, env={"PATH": "/usr/bin:/bin", "LC_ALL": "C", "MANWIDTH": "120", "MANPAGER": "cat"}).stdout

t = re.sub(r".\x08", "", sh("man 2 syscall"))
check(re.search(r"x86-64\s+rdi\s+rsi\s+rdx\s+r10\s+r8\s+r9", t) is not None, "Q1  the 4th system call argument of x86-64 is in r10 (man 2 syscall)")
h = sh("grep -n 'define O_NONBLOCK' /usr/include/asm-generic/fcntl.h")
check("00004000" in h and int("4000", 8) == 2048, "Q2  O_NONBLOCK = 04000 octal = 2048 (asm-generic/fcntl.h)", h)
e = re.sub(r".\x08", "", sh("man 5 elf"))
check("0x7f" in e and "'E'" in e and "'L'" in e and "'F'" in e, "Q3  ELF files begin 0x7f 'E' 'L' 'F' (man 5 elf)")
check(sh("head -c 4 /bin/ls | xxd -p").strip() == "7f454c46", "Q3  and /bin/ls does")
p = re.sub(r".\x08", "", sh("man 7 pipe"))
check("PIPE_BUF is 4096 bytes" in " ".join(p.split()), "Q4  PIPE_BUF is 4096 bytes on Linux (man 7 pipe)")
check("#define PIPE_BUF        4096" in " ".join(sh("grep -n PIPE_BUF /usr/include/linux/limits.h").split()).replace("  ", " ") or "4096" in sh("grep -n 'define PIPE_BUF' /usr/include/linux/limits.h"), "Q4  and the header agrees (linux/limits.h)")
x = " ".join(re.sub(r".\x08", "", sh("man 2 execve")).split())
check("argv[argc] will be a null pointer" in x and "envp array must be terminated by a null pointer" in x, "Q5  argv and envp end with a null pointer (man 2 execve)")
m = sh("llvm-mc --help | grep -E -- '--triple='")
check("Target triple to assemble for" in m, "Q6  llvm-mc --triple= chooses the target to assemble for", m)
d = sh("d=$(mktemp -d); printf 'out.txt: a.txt b.txt\\n\\t@echo \"target=$@ first=$< all=$^\"\\n' > $d/Makefile; touch $d/a.txt $d/b.txt; make -s -C $d; rm -rf $d")
check(d.strip() == "target=out.txt first=a.txt all=a.txt b.txt", "Q7  in make, $@ is the target, $< the first prerequisite, $^ all of them (by experiment)", d)
check(sh("getconf PAGESIZE").strip() == "4096", "Q8  the page size is 4096 (getconf PAGESIZE)")
w = " ".join(sh("man 2 write").split())
check("EINTR The call was interrupted by a signal before any data was written" in w, "Q9  write can fail with EINTR when interrupted before writing anything (man 2 write)")
l = sh("llvm-objdump --help | grep -- '--disassembler-color'")
check("--disassembler-color=mode" in l, "Q10 llvm-objdump colours its disassembly with --disassembler-color=on", l)
k = sh("man -k 'copy files' | head -3")
check(re.search(r"^cp \(1\)\s+- copy files and directories", k, re.M) is not None, "Q11 man -k 'copy files' finds cp(1)", k)
s = sh("python3 -I ../../../chapters/23-documentation/syscallinfo.py getrandom")
check("rdx = unsigned int flags" in s and "(mov eax, 318)" in s, "Q12 getrandom: number 318, flags in rdx (syscallinfo.py)", s)
sys.exit(1 if fail else 0)
