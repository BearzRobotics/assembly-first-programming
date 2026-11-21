#!/usr/bin/env python3
"""vm_sysinternals.py - re-record the Sysinternals transcripts of Chapters 19, 21 and 22 on a real Windows machine.
Needs the Sysinternals Suite in C:\\Tools\\Sysinternals on a Windows 11 machine reachable by ssh and scp (the official
SysinternalsSuite.zip, unpacked there), and, as for vm_record.py, three variables in the environment so that no address or password
is ever written in the repository:   WINSSH=/path/to/ssh-wrapper  WINSCP=/path/to/scp-wrapper  WINHOST=user@address
The chapters' own programs (cross-built by `make` in Chapters 21 and 22) are copied to C:\\book2\\sysint on that machine; nothing else
on it is changed. Process Monitor is always terminated before the script ends.
Without the variables the script does nothing and `make test` uses the transcripts that are already recorded:
    Chapter 22: windows/sysint/*.txt     Chapter 21: transcripts/sysint-*.txt     Chapter 19: transcripts/sysint-suite.txt
Everything that is machine-dependent (process ids, addresses, dates, handle values, the list of what starts at logon) is left out or
normalised; the transcripts keep the names, the order and the results.
usage: vm_sysinternals.py [OUTROOT]     (default: the chapters' own directories; with OUTROOT, writes OUTROOT/{18,20,21}/*.txt)"""
import csv
import io
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CHAPTERS = os.path.dirname(HERE)
SSH, SCP, HOST = os.environ.get("WINSSH"), os.environ.get("WINSCP"), os.environ.get("WINHOST")
SI = "C:\\Tools\\Sysinternals\\"
PM = SI + "Procmon64.exe -accepteula"
D = "C:\\book2\\sysint"


def available():
    return bool(SSH and SCP and HOST)


def run(cmd, timeout=300):
    """one cmd.exe command line on the guest; the tools answer in UTF-16 when not on a console, so NUL bytes are dropped"""
    p = subprocess.run([SSH, cmd], capture_output=True, timeout=timeout)
    b = (p.stdout + p.stderr).replace(b"\x00", b"").replace(b"\xff\xfe", b"")
    return b.decode("cp1252", "replace").replace("\r", "")


def wait_gone(terminate=False):
    """Process Monitor must not be running when the log is opened, and must not be left running at the end: ask it to terminate,
    wait up to a minute for it to go, and only then (it is our own instance) end it by force"""
    for i in range(30):
        if terminate and i % 10 == 0:
            run(f"{PM} -terminate")
        if "Procmon" not in run("tasklist /fi \"imagename eq Procmon64.exe\" /nh"):
            return
        run("ping -n 3 127.0.0.1 >nul")
    run("taskkill /im Procmon64.exe /f")


def kept(text, *needles):
    return [l.rstrip() for l in text.split("\n") if any(n in l for n in needles)]


def procmon_rows(csv_text):
    """split a Process Monitor CSV export into the processes of the five sample runs, in order: returns {label: [rows]}"""
    rows = list(csv.DictReader(io.StringIO(csv_text.lstrip("\ufeff\u00ef\u00bb\u00bf"))))
    return rows


def cmdline(detail):
    m = re.search(r"Command line: (.*?), Current directory", detail)
    return " ".join(m.group(1).split()) if m else ""


def base(p):
    return p.replace("\\", "/").split("/")[-1]


def rel(p):
    return p.replace(D + "\\", ".\\")


def by_start(rows, image, pos):
    """the PID of the POS-th process (0-based) whose Process Start event names IMAGE, in time order"""
    pids = []
    for r in rows:
        if r["Process Name"].lower() == image and r["Operation"] == "Process Start" and r["PID"] not in pids:
            pids.append(r["PID"])
    return pids[pos]


def events(rows, pid):
    return [r for r in rows if r["PID"] == pid]


def fmt(op, what, result="", detail=""):
    return "  ".join(x for x in (f"{op:<18}", what, result, detail) if x).rstrip()


def lines_for(rows, pid, want_file=None):
    """the common frame: Process Start, the images loaded, the selected file events, Process Exit"""
    out = []
    for r in events(rows, pid):
        op, path, res, det = r["Operation"], r["Path"], r["Result"], r["Detail"]
        if op == "Process Start":
            out.append(fmt(op, cmdline(det)))
        elif op == "Load Image" and base(path).lower() != "apphelp.dll":
            out.append(fmt(op, base(path)))
        elif op == "Process Exit":
            out.append(fmt(op, re.match(r"Exit Status: \d+", det).group(0)))
        elif want_file and want_file(op, path, res, det):
            out.append(want_file(op, path, res, det))
    return out


def capture(outroot=None):
    """returns {(chapter, filename): text}"""
    res = {}
    # ---- put the programs on the guest
    c20, c21 = os.path.join(CHAPTERS, "21-windows-apis-and-runtime-behavior", "out"), os.path.join(HERE, "out")
    files = [os.path.join(c21, f) for f in ("greeter.exe", "clicker.exe", "host.exe", "plugin.dll", "helper.dll", "badge.exe")]
    files += [os.path.join(c20, f) for f in ("apisurvey.exe", "plug2.dll")]
    run(f"mkdir {D} 2>nul & echo.")
    r = subprocess.run([SCP] + files + [f"{HOST}:{D.replace(chr(92), '/')}/"], capture_output=True, text=True, timeout=300)
    if r.returncode:
        sys.exit("scp failed: " + r.stderr)

    # ---- Process Monitor: one capture of the four runs, then terminated, converted to CSV, and filtered here
    run(f"cd /d {D} && del pm.pml pm.csv greeter.log 2>nul & echo.")
    # one ssh session for the whole capture: Windows ends what a session started when the session ends, and a Process Monitor ended
    # that way leaves a log that was never closed
    try:
        run(f"cd /d {D} && start \"\" /b {PM} -quiet -minimized -backingfile {D}\\pm.pml & {PM} -waitforidle & "
            f"greeter.exe Ada & apisurvey.exe >nul & host.exe >nul & ren helper.dll helper.dll.off & host.exe >nul & "
            f"ren helper.dll.off helper.dll & del greeter.log & ping -n 4 127.0.0.1 >nul & {PM} -terminate & ping -n 3 127.0.0.1 >nul", timeout=180)
    finally:
        wait_gone(terminate=True)
        run(f"cd /d {D} && ren helper.dll.off helper.dll 2>nul & echo.")
    try:
        run(f"cd /d {D} && {PM} -quiet -openlog pm.pml -saveas pm.csv", timeout=180)
    finally:
        wait_gone()
    tmp = tempfile.mkdtemp(prefix="sysint-")
    r = subprocess.run([SCP, f"{HOST}:{D.replace(chr(92), '/')}/pm.csv", tmp + "/"], capture_output=True, text=True, timeout=300)
    if r.returncode:
        sys.exit("scp of the Process Monitor log failed: " + r.stderr)
    rows = procmon_rows(open(os.path.join(tmp, "pm.csv"), encoding="utf-8", errors="replace").read())
    run(f"cd /d {D} && del pm.pml pm.csv 2>nul & echo.")

    # greeter.exe Ada (Chapter 22): the log file it appends to
    g = by_start(rows, "greeter.exe", 0)

    def gfile(op, path, rs, det):
        if "greeter.log" in path and op in ("CreateFile", "WriteFile", "CloseFile"):
            d = re.search(r"Length: \d+", det)
            return fmt(op, rel(path), rs, d.group(0) if d else "")
    res[(21, "procmon-greeter.txt")] = "# greeter.exe Ada   (Process Monitor, the events of this process: starts, images, the log file, exit)\n" \
        + "\n".join(lines_for(rows, g, gfile)) + "\n"

    # host.exe (Chapter 22): the plugin and its dependency, then again with helper.dll renamed
    def hfile(op, path, rs, det):
        if base(path).lower() in ("plugin.dll", "helper.dll") and op == "CreateFile" and "Execute" in det:
            return fmt(op, rel(path), rs)
        if base(path).lower() == "helper.dll" and rs == "NAME NOT FOUND" and (path.startswith(D) or path.lower() in ("c:\\windows\\system32\\helper.dll", "c:\\windows\\system\\helper.dll", "c:\\windows\\helper.dll")):
            return fmt(op, rel(path), rs)           # the directories of PATH that follow are this machine's own
    res[(21, "procmon-host.txt")] = ("# host.exe   (everything in place)\n" + "\n".join(lines_for(rows, by_start(rows, "host.exe", 0), hfile))
                                     + "\n# host.exe   (helper.dll renamed: the static dependency of plugin.dll is gone)\n"
                                     + "\n".join(lines_for(rows, by_start(rows, "host.exe", 1), hfile)) + "\n")

    # apisurvey.exe (Chapter 21): files, registry, process creation
    a = by_start(rows, "apisurvey.exe", 0)
    child = by_start(rows, "apisurvey.exe", 1)

    def afile(op, path, rs, det):
        if "ch20-note.txt" in path and op in ("WriteFile", "ReadFile", "SetDispositionInformationEx"):
            d = re.search(r"Length: \d+", det)
            return fmt(op, path, rs, d.group(0) if d else "")
        if "ch20-note.txt" in path and op == "CreateFile" and ("Generic Read/Write" in det or rs == "NAME NOT FOUND"):
            d = re.search(r"Disposition: \w+", det)
            return fmt(op, path, rs, d.group(0) if d else "")
        if base(path) == "plug2.dll" and op == "CreateFile" and "Execute" in det:
            return fmt(op, rel(path), rs)
        if "BookTwo" in path and op in ("RegCreateKey", "RegSetValue", "RegQueryValue", "RegDeleteKey"):
            d = re.search(r"Disposition: \w+|Type: \w+, Length: \d+, Data: .*", det)
            return fmt(op, path, rs, d.group(0) if d else "")
        if op == "Process Create":
            return fmt(op, cmdline("Command line: " + det.split("Command line: ")[1] + ", Current directory"), rs)
    lines = lines_for(rows, a, afile)
    seen, outl = None, []
    for l in lines:
        if l != seen:                                     # a repeated line (the same query twice) is shown once
            outl.append(l)
        seen = l
    res[(20, "sysint-procmon-apisurvey.txt")] = ("# apisurvey.exe   (Process Monitor, filtered to this process; the child it starts exits with " +
                                                 re.search(r"Exit Status: \d+", " ".join(x["Detail"] for x in events(rows, child) if x["Operation"] == "Process Exit")).group(0) +
                                                 ")\n" + "\n".join(x for x in outl if not x.startswith("Load Image")) + "\n")
    res[(20, "sysint-procmon-apisurvey.txt")] += "images loaded: " + " ".join(l.split()[-1] for l in outl if l.startswith("Load Image")) + "\n"

    # ---- handle.exe and ListDLLs on a running program (clicker.exe waits for messages)
    out = run(f"cd /d {D} && start \"\" /b clicker.exe & ping -n 4 127.0.0.1 >nul & {SI}handle64.exe -accepteula -nobanner -a -p clicker.exe & "
              f"echo @@@ & {SI}Listdlls64.exe -accepteula -nobanner clicker.exe & taskkill /im clicker.exe /f >nul & echo.", timeout=120)
    hand, dlls = out.split("@@@")
    hl = []
    types = set()
    for l in hand.split("\n"):
        m = re.match(r"\s*[0-9A-F]+:\s+(\w+)\s*(\(...\))?\s*(.*)$", l)
        if m:
            types.add(m.group(1))
            name = m.group(3).strip()
            if (m.group(1) in ("Key", "Directory", "Desktop") or (m.group(1) == "File" and name.startswith("C:"))) and not re.search(r"\d{3,}", name):
                hl.append(f"{m.group(1):<10} " + (m.group(2) + " " if m.group(2) else "") + name)
    res[(20, "sysint-handle-clicker.txt")] = ("# handle64 -a -p clicker.exe   (handle values and the unnamed handles are left out)\nhandle types: " + " ".join(sorted(types))
                                              + "\n" + "\n".join(sorted(set(hl))) + "\n")
    mods = [base(l.split(None, 2)[-1]) for l in dlls.split("\n") if re.match(r"^0x[0-9a-f]+\s+0x[0-9a-f]+\s+\S", l)]
    mods = [m for m in mods if m.lower() != "apphelp.dll"]
    res[(20, "sysint-listdlls-clicker.txt")] = "# listdlls64 clicker.exe   (the module names, in load order; bases and sizes differ at every run)\n" + "\n".join(mods) + "\n"

    # ---- strings, sigcheck (Chapter 22)
    s = run(f"cd /d {D} && {SI}strings64.exe -accepteula -nobanner -n 6 host.exe | findstr plugin & echo @@@ & "
            f"{SI}strings64.exe -accepteula -nobanner -n 5 clicker.exe | findstr /c:\"Click me\" /c:\"Chapter 21\"")
    h, c = s.split("@@@")
    res[(21, "strings.txt")] = ("# strings64 -n 6 host.exe | findstr plugin\n" + "\n".join(kept(h, "plugin")) + "\n"
                                "# strings64 -n 5 clicker.exe | findstr /c:\"Click me\"   (the string table is UTF-16: strings.exe prints it)\n"
                                + "\n".join(kept(c, "Click me")) + "\n")
    sg = ""
    for f, cmd in (("greeter.exe", f"{SI}sigcheck64.exe -accepteula -nobanner greeter.exe"),
                   ("kernel32.dll", f"{SI}sigcheck64.exe -accepteula -nobanner C:\\Windows\\System32\\kernel32.dll"),
                   ("Procmon64.exe", f"{SI}sigcheck64.exe -accepteula -nobanner {SI}Procmon64.exe")):
        t = run(f"cd /d {D} && {cmd}")
        sg += f"# sigcheck64 {f}\n" + "\n".join(re.sub(r"\s+", " ", l.strip()) for l in t.split("\n")
                                                if re.match(r"\s*(Verified|Publisher|Company|Description|MachineType):", l)) + "\n"
    res[(21, "sigcheck.txt")] = sg

    # ---- the suite itself (Chapter 19): signature of the tools, size of the folder, and what Autoruns lists
    verified = []
    for tool in ("Procmon64", "handle64", "autorunsc64", "Listdlls64", "strings64"):
        verified += re.findall(r"^\s*Verified:\s*(.*)$", run(f"{SI}sigcheck64.exe -accepteula -nobanner {SI}{tool}.exe"), flags=re.M)
    n = re.search(r"(\d+) File\(s\)", run(f"dir /s /a-d {SI[:-1]} | find \"File(s)\""))
    au = run(f"{SI}autorunsc64.exe -accepteula -nobanner -a * -c", timeout=300).lstrip("\ufeff").split("\n")
    rows_a = list(csv.DictReader(io.StringIO("\n".join(au))))
    cats = sorted({r["Category"] for r in rows_a if r.get("Category")})
    here = sum(1 for r in rows_a if r.get("Image Path", "").lower().startswith("c:\\book2"))
    res[(18, "sysint-suite.txt")] = (
        f"# sigcheck64 Procmon64.exe handle64.exe autorunsc64.exe Listdlls64.exe strings64.exe   (Authenticode status of five of the tools)\n"
        f"verified: {' '.join(verified)}\n"
        f"files in C:\\Tools\\Sysinternals: {n.group(1) if n else '?'}\n"
        f"# autorunsc64 -a * -c   (CSV: the columns, the categories present on this machine, and how many entries point into C:\\book2)\n"
        f"columns: {','.join(au[0].split(',')[:11]) if au else ''}\n"
        f"categories: {' '.join(cats)}\nentries from C:\\book2: {here}\n")
    return res


def paths(outroot):
    def p(ch, name):
        if outroot:
            d = os.path.join(outroot, str(ch))
        elif ch == 21:
            d = os.path.join(HERE, "windows", "sysint")
        else:
            d = os.path.join(CHAPTERS, {18: "19-building-a-windows-analysis-environment", 20: "21-windows-apis-and-runtime-behavior"}[ch], "transcripts")
        os.makedirs(d, exist_ok=True)
        return os.path.join(d, name)
    return p


if __name__ == "__main__":
    if not available():
        print("vm_sysinternals.py: WINSSH, WINSCP and WINHOST are not set: nothing recorded")
        sys.exit(0)
    p = paths(sys.argv[1] if len(sys.argv) > 1 else None)
    try:
        res = capture()
    finally:
        wait_gone(terminate=True)                        # whatever happened, Process Monitor does not stay
    for (ch, name), text in res.items():
        with open(p(ch, name), "w", encoding="utf-8") as f:
            f.write(text)
        print("recorded", ch, name)
