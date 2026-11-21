#!/usr/bin/env python3
"""check_ch22.py - re-derive the answers to the Chapter 22 exercises (builds the chapter; uses Wine 10.0 and Ghidra headless)."""
import os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "22-investigating-windows-applications"))
GH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "tools", "ghidra.sh"))
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(cmd, cwd=CH, env=None, timeout=300):
    e = dict(os.environ, WINEDEBUG="-all")
    if cmd and cmd[0] == "wine" and shutil.which("xvfb-run"):    # Wine headless: its windows must not take the focus
        cmd = ["xvfb-run", "-a"] + list(cmd)
    e.update(env or {})
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, env=e, timeout=timeout)
    return p.returncode, p.stdout.decode("latin1").replace("\r", ""), "".join(l for l in p.stderr.decode("latin1").splitlines(True) if not l.startswith("X connection to"))


subprocess.run(["make", "-s", "-C", CH], check=True, capture_output=True)
out = os.path.join(CH, "out")

# ---- ex1: the console program's contract
tmp = tempfile.mkdtemp()
shutil.copy(os.path.join(out, "greeter.exe"), tmp)
cases = [([], {}, "hello, world", 5), (["Ada"], {}, "hello, Ada", 3), (["--version"], {}, "greeter 1.0 (chapter 22)", 0),
         ([], {"GREETER_NAME": "Zed"}, "hello, Zed", 3), (["Ada"], {"GREETER_NAME": "Zed"}, "hello, Ada", 3)]
for args, env, text, rc in cases:
    r, o, _ = run(["wine", "greeter.exe"] + args, cwd=tmp, env=env)
    check(r == rc and o.strip() == text, f"ex1: greeter {args} {env} -> {text!r}, exit {rc}")
log = open(os.path.join(tmp, "greeter.log"), "rb").read()
check(log.endswith(b"hello, Ada\r\n") and b"version" not in log, "ex1: the log gets the greeting lines with CR LF, not the version line")
_, d, _ = run([GH, "out/greeter.exe", "decompile", "main"])
check('CreateFileA("greeter.log",4,1,(LPSECURITY_ATTRIBUTES)0x0,4,0x80,(HANDLE)0x0)' in d, "ex1: CreateFileA flags 4, 1, 4, 0x80 in the decompilation")
check("GetStdHandle(0xfffffff5)" in d and 'GetEnvironmentVariableA("GREETER_NAME"' in d, "ex1: GetStdHandle(-11) and GetEnvironmentVariableA")

# ---- ex2: the menu and the handlers
_, m, _ = run(["python3", "pe.py", "menu", "out/clicker.exe"])
ids = re.findall(r"^\s*(\S.*?)\s+id (\d+)$", m, re.M)
check([i for _, i in ids] == ["101", "102", "0", "104", "103"], f"ex2: menu IDs 101 102 (separator) 104 103: {[i for _, i in ids]}")
_, w, _ = run([GH, "out/clicker.exe", "decompile", "wnd_proc"])
check("param_2 == 0x111" in w and "(int)param_3 - 0x65U & 0xffff" in w and "case 9:" in w and "DialogBoxParamA(g_inst,(LPCSTR)0x12c" in w,
      "ex2: WM_COMMAND switch with cases 0..3 and 9, dialog 0x12c")
_, t, _ = run(["wine", "out/clicker.exe", "--selftest", "--trace"])
check(t.split() == ["WM_CREATE"] + ["WM_COMMAND", "click"] * 7 + ["WM_CLOSE", "WM_DESTROY"], "ex2/21.5: the message trace under Wine (no WM_TIMER)")
r, _, _ = run(["wine", "out/clicker.exe", "--selftest"])
check(r == 5, "21.6: exit status 5 (limit from the RCDATA resource, default 3, 7 clicks posted)")

# ---- ex3: resources
_, rs, _ = run(["python3", "pe.py", "resources", "out/clicker.exe"])
check([l.split()[0] for l in rs.strip().split("\n")] == ["MENU", "DIALOG", "STRING", "RCDATA", "VERSION"], "ex3: five resources")
_, raw, _ = run(["python3", "pe.py", "raw", "out/clicker.exe", "10", "310"])
check(raw == "step=1\nlimit=5\nnote=this block is an RCDATA resource\n", "ex3: the RCDATA text")
_, st, _ = run(["python3", "pe.py", "strings", "out/clicker.exe"])
check(st.split("\n")[:4] == ["201: Clicker", "202: Click me", "203: Clicks so far: %d", "204: clicker 1.0, written for Chapter 21 of Reverse Engineering"],
      "ex3: the string table (IDs 201-204 in block 13)")
_, wm, _ = run([GH, "out/clicker.exe", "decompile", "WinMain"])
check("LoadStringA(hInstance,0xc9," in wm and "FindResourceA(hInstance,(LPCSTR)0x136,(LPCSTR)0xa)" in wm, "ex3/ex5: LoadStringA 0xc9 and FindResourceA 0x136, type 0xa in WinMain")
check("0xca" in w and "0xcb" not in wm and "0xcc" not in wm and "0xcc" not in w, "ex3: ID 202 (0xca) is asked for in wnd_proc; 204 (0xcc) is never asked for")

# ---- ex4: dependencies
def dlls(f):
    _, o, _ = run(["python3", "pe.py", "imports", f])
    return sorted(re.findall(r"^(\S+\.dll) \(\d+\)", o, re.M))


check(dlls("out/host.exe") == ["KERNEL32.dll", "msvcrt.dll"], "ex4: host.exe imports KERNEL32 and msvcrt only")
check(dlls("out/plugin.dll") == ["KERNEL32.dll", "helper.dll", "msvcrt.dll"], "ex4: plugin.dll imports helper.dll")
_, s, _ = run(["strings", "-a", "out/host.exe"])
check("plugin.dll" in s and "plugin_run" in s and "plugin_name" in s, "ex4: host.exe contains the plugin's name and its export names as strings")
t2 = tempfile.mkdtemp()
for f in ("host.exe", "plugin.dll"):
    shutil.copy(os.path.join(out, f), t2)
r, o, _ = run(["wine", "host.exe"], cwd=t2)
check(r == 2 and "cannot load plugin.dll" in o, "ex4: without helper.dll LoadLibraryA fails: 'cannot load plugin.dll', exit 2")
shutil.copy(os.path.join(out, "helper.dll"), t2)
r, o, _ = run(["wine", "host.exe"], cwd=t2)
check(r == 0 and o.strip() == "plugin adder: run(2, 3) = 53", "ex4: with helper.dll it works: run(2, 3) = 53")

# ---- ex5: window class and creation
check('"ClickerWindow"' in wm and "0xcf0000" in wm and "0x104,0x8c" in wm and "0x14000157b" in wm, "ex5: class name, style 0xcf0000, size 0x104 x 0x8c, wnd_proc address")
check('"BUTTON"' in w and "0x50000000,10,10,100,0x1c" in w and "(HMENU)0x6e" in w, "ex5: BUTTON control style 0x50000000 and ID 0x6e")
_, fl, _ = run([GH, "out/clicker.exe", "functions"])
check(re.search(r"^14000157b\s+\d+ wnd_proc$", fl, re.M) is not None, "ex5: wnd_proc is at 0x14000157b")

# ---- ex6: pe.py against llvm-readobj
for f in ("greeter.exe", "clicker.exe", "host.exe", "plugin.dll", "helper.dll", "badge.exe"):
    _, mine, _ = run(["python3", "pe.py", "imports", "out/" + f])
    a = re.findall(r"^(\S+\.dll) \((\d+)\)", mine, re.M)
    _, ll, _ = run(["llvm-readobj", "--coff-imports", "out/" + f])
    b = []
    for blk in re.split(r"Import \{", ll)[1:]:
        name = re.search(r"Name: (\S+)", blk).group(1)
        b.append((name, str(len(re.findall(r"Symbol:", blk)))))
    check(a == b, f"ex6: {f}: pe.py and llvm-readobj list the same DLLs and counts {a}")

# ---- the challenge
_, a1, _ = run(["strings", "-a", "out/badge.exe"])
_, a2, _ = run(["strings", "-a", "-el", "out/badge.exe"])
check("--night" not in a1 and "--list" not in a1 and "--night" in a2 and "--list" in a2, "challenge: the options are UTF-16 strings (found by strings -el only)")
_, sb, _ = run(["python3", "pe.py", "strings", "out/badge.exe"])
check("7: night shift: doors lock at 22:00" in sb, "challenge: message 7 in the string table")
for args, text, rc in [([], "usage: badge NAME | badge --list", 1), (["Ada"], "welcome, Ada", 0), (["--list"], "badge list: (none yet)", 0),
                       (["--night"], "night shift: doors lock at 22:00", 42), (["--x"], "unknown option", 2)]:
    r, o, _ = run(["wine", "out/badge.exe"] + args)
    check(r == rc and o.strip() == text, f"challenge: badge {args} -> {text!r}, exit {rc}")

# ---- the documentation exercise
dis = run(["llvm-objdump", "-d", "-M", "intel", "--no-show-raw-insn", "--start-address=0x140001a81", "--stop-address=0x140001a9d", "out/clicker.exe"])[1]
check(re.search(r"call\s+rsi\n.*test\s+eax, eax\n.*\bjg\b", dis) is not None, "doc: the message loop is call rsi; test eax, eax; jg")

# ---- the transcripts recorded on Windows 11 (windows/*.txt): always checked; re-recorded and compared when a Windows machine is configured
W = os.path.join(CH, "windows")
rd = lambda n: open(os.path.join(W, n), encoding="utf-8").read()
check("10.0.22631" in rd("ver.txt"), "windows: recorded on Windows 11 23H2, build 10.0.22631")
check(rd("greeter.txt") == "hello, world\nexit=5\nhello, Ada\nexit=3\ngreeter 1.0 (chapter 22)\nexit=0\nhello, Zed\nexit=3\n", "windows: greeter transcript = the Wine results of ex1")
check(rd("greeter.log.txt").split() == " ".join(f"{b:02x}" for b in b"hello, world\r\nhello, Ada\r\nhello, Zed\r\n").split(), "windows: greeter.log bytes (CR LF line ends, three lines, no version line)")
ct = rd("clicker.txt").split("\n")
check(ct[0] == "exit=5" and ct[-2] == "exit=5" and [l for l in ct[1:-2] if l] == ["WM_CREATE"] + ["WM_COMMAND click"] * 7 + ["WM_CLOSE", "WM_DESTROY"],
      "windows: clicker: the same message trace and exit status 5 as under Wine, no WM_TIMER")
check(rd("badge.txt") == "usage: badge NAME | badge --list\nexit=1\nwelcome, Ada\nexit=0\nbadge list: (none yet)\nexit=0\nnight shift: doors lock at 22:00\nexit=42\nunknown option\nexit=2\n",
      "windows: badge transcript = the challenge answer")
check(rd("host.txt") == "plugin adder: run(2, 3) = 53\nexit=0\ncannot load plugin.dll\nexit=2\n", "windows: host with and without helper.dll = ex4")
ml = rd("modload.txt").split()
check(ml[0] == "host.exe" and ml.index("plugin.dll") < ml.index("helper.dll") and ml.index("msvcrt.dll") < ml.index("plugin.dll"), f"windows: module load order {ml}")
ex = rd("exports.txt")
check("HeapAlloc  ordinal 877  forwarded to NTDLL.RtlAllocateHeap" in ex and "WriteFile  ordinal 1612  rva 0x20a90" in ex, "windows: kernel32 exports (HeapAlloc forwarded, WriteFile real code)")
check(rd("kernel32-writefile.txt").startswith("jmp\tqword ptr [rip + "), "windows: kernel32!WriteFile is one jmp through the IAT")
nt = rd("ntdll-stubs.txt")
check("NtWriteFile:\n    mov\tr10, rcx\n    mov\teax, 0x8\n" in nt and "mov\teax, 0x55" in nt and "mov\teax, 0xf\n" in nt, "windows: ntdll stubs, system call numbers 0x8, 0x55, 0xf on this build")
# ---- the Sysinternals transcripts (windows/sysint/*.txt, recorded by vm_sysinternals.py on Windows 11 with the official Sysinternals Suite)
SI = os.path.join(W, "sysint")
rs = lambda n: open(os.path.join(SI, n), encoding="utf-8").read()
st = rs("strings.txt")
hs = subprocess.run(["strings", "-a", os.path.join(out, "host.exe")], capture_output=True, text=True).stdout
check(all(x in hs and f"\n{x}\n" in st for x in ("plugin.dll", "plugin_name", "plugin_run")), "sysint: strings.exe finds the plugin's name and exports that `strings -a` finds on Linux")
check("Click me" in st and "Click me" not in subprocess.run(["strings", "-a", os.path.join(out, "clicker.exe")], capture_output=True, text=True).stdout,
      "sysint: strings.exe prints the UTF-16 string 'Click me' that Linux strings does not")
sg = rs("sigcheck.txt")
check("# sigcheck64 greeter.exe\nVerified: Unsigned" in sg and "Publisher: Microsoft Windows\nCompany: Microsoft Corporation" in sg and "Description: Process Monitor" in sg, "sysint: sigcheck: our program is unsigned, kernel32.dll and Procmon64.exe are signed by Microsoft")
pg = rs("procmon-greeter.txt").split("\n")
imgs = [l.split()[-1] for l in pg if l.startswith("Load Image")]
check([i.lower() for i in imgs] == ["greeter.exe", "ntdll.dll", "kernel32.dll", "kernelbase.dll"] + [d.lower() for d in dlls("out/greeter.exe") if d.lower() != "kernel32.dll"],
      f"sysint: Process Monitor's image list for greeter.exe = itself, ntdll, its imports and KernelBase {imgs}")
check("Process Start       greeter.exe Ada" in pg and f"WriteFile           .\\greeter.log  SUCCESS  Length: {len(b'hello, Ada' + bytes([13, 10]))}" in pg and pg[-2] == "Process Exit        Exit Status: 3",
      "sysint: Process Monitor: the 12 bytes appended to greeter.log, exit status 3 (len('Ada'))")
ph = rs("procmon-host.txt")
good, bad_ = ph.split("# host.exe   (helper.dll renamed")
check(good.count("CreateFile          .\\helper.dll  SUCCESS") == 1 and good.rstrip().endswith("Exit Status: 0") and "Exit Status: 2" in bad_, "sysint: Process Monitor: host.exe finds helper.dll beside plugin.dll (exit 0), and without it ends with status 2")
check("NAME NOT FOUND" in bad_ and bad_.index("Load Image          plugin.dll") < bad_.index("helper.dll  NAME NOT FOUND") and bad_.count("C:\\Windows\\System32\\helper.dll") == 2,
      "sysint: the missing static dependency is searched for after plugin.dll is mapped: the application directory, then System32 (twice)")
check("exit=2" in rd("host.txt") and "cannot load plugin.dll" in rd("host.txt"), "sysint: host.txt (without helper.dll) says the same as the Process Monitor trace: exit 2")
c20 = os.path.join(CH, "..", "21-windows-apis-and-runtime-behavior", "transcripts")
ld = open(os.path.join(c20, "sysint-listdlls-clicker.txt")).read().split("\n")[1:]
need = {d.lower() for d in dlls("out/clicker.exe")} | {"ntdll.dll", "kernelbase.dll", "clicker.exe"}
check(need <= {m.lower() for m in ld}, f"sysint: ListDLLs of the running clicker.exe has every DLL it imports, plus ntdll and KernelBase: missing {sorted(need - {m.lower() for m in ld})}")
if os.environ.get("WINSSH") and os.environ.get("WINSCP") and os.environ.get("WINHOST"):
    tmpw = tempfile.mkdtemp()
    r = subprocess.run([sys.executable, "-I", os.path.join(CH, "vm_record.py"), tmpw], capture_output=True, text=True)
    check(r.returncode == 0, "windows: vm_record.py ran against the configured machine")
    for f in sorted(x for x in os.listdir(W) if os.path.isfile(os.path.join(W, x))):
        a, b = rd(f), open(os.path.join(tmpw, f), encoding="utf-8").read()
        if f == "modload.txt":
            a, b = [x for x in a.split() if x.lower() != "apphelp.dll"], [x for x in b.split() if x.lower() != "apphelp.dll"]
        check(a == b, f"windows: re-recorded {f} is identical")
    tmps = tempfile.mkdtemp()
    r = subprocess.run([sys.executable, "-I", os.path.join(CH, "vm_sysinternals.py"), tmps], capture_output=True, text=True)
    check(r.returncode == 0, "sysint: vm_sysinternals.py ran against the configured machine")
    for ch, d in (("21", SI), ("20", c20), ("18", os.path.join(CH, "..", "19-building-a-windows-analysis-environment", "transcripts"))):
        for f in sorted(os.listdir(os.path.join(tmps, ch))):
            check(open(os.path.join(d, f), encoding="utf-8").read() == open(os.path.join(tmps, ch, f), encoding="utf-8").read(), f"sysint: re-recorded {ch}/{f} is identical")
else:
    print("skip  windows: no Windows machine configured (WINSSH, WINSCP, WINHOST): the recorded transcripts were checked")
print("failures:", bad)
sys.exit(1 if bad else 0)
