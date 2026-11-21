#!/usr/bin/env python3
"""urlflow.py - follow a command-line argument through the stripped curl, dynamically.

    python3 urlflow.py url URL        stop every time curl_url_set (found by its address) is called; print its arguments and,
                                      for the first call, the chain of callers (names from the symbol build: the answer key)
    python3 urlflow.py send [curl-args]   run curl against the lab's HTTP server (with-server.sh) and stop at the first
                                      sendto system call: show the bytes about to be sent and the chain of callers

The stripped binary has no names. gdb shows frames as '?? ()'; curlkey.py puts the names from the symbol build to them."""
import os, re, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # python3 -I does not do it
import curlkey

HERE = os.path.dirname(os.path.abspath(__file__))
curl = curlkey.STRIPPED
mode = sys.argv[1]
URL_SET = curlkey.by_name("curl_url_set")[0]


def gdb(script, args, env=None):
    with tempfile.NamedTemporaryFile("w", suffix=".gdb", delete=False) as f:
        f.write("set debuginfod enabled off\nset pagination off\nset startup-with-shell off\n" + script)
        name = f.name
    out = subprocess.run(["gdb", "-batch", "-x", name, "--args", curl] + args, capture_output=True, text=True,
                         timeout=300, env=env).stdout
    os.unlink(name)
    return out


def chain(text):
    """The frames of the first 'bt' in text, as (name, offset, size) from the answer key; stops at __libc_start_call_main."""
    rows = []
    for m in re.finditer(r"^#(\d+)\s+(0x[0-9a-f]+) in (\S+)", text, re.M):
        if m.group(3) != "??":
            if rows:
                break          # the C library's frames at the bottom (__libc_start_call_main): stop
            continue           # the C library's frames at the top (send, the system call wrapper): skip
        rows.append(curlkey.func_at(curlkey.to_file(int(m.group(2), 16))))
    return rows


if mode == "url":
    url = sys.argv[2]
    out = gdb(f"""starti
break *({curlkey.GDB_BASE:#x} + {URL_SET:#x})
commands
silent
printf "CALL what=%d part=%s flags=%#x\\n", $esi, (char*)$rdx, $ecx
bt 12
continue
end
continue
""", ["-s", url])
    calls = re.findall(r"^CALL what=(\d+) part=(.*) flags=(0x[0-9a-f]+)$", out, re.M)
    print(f"curl_url_set was called {len(calls)} times; the first {min(3, len(calls))}:")
    for what, part, flags in calls[:3]:
        print(f"  what={what:>2}  flags={flags:>6}  part={part}")
    first = out.split("CALL ", 2)[1]
    print("who called it the first time (innermost first):")
    syms = dict((a, s) for a, s, n in curlkey.text_symbols())
    for f in chain(first):
        print(f"  {f[0]:<28} +{f[2]:#06x}  (function starts at {f[1]:#x}, {syms[f[1]]} bytes)")
elif mode == "send":
    extra = sys.argv[2:]
    port_url = "http://127.0.0.1:18097/hello.txt"
    script = f"""starti
catch syscall sendto
commands
silent
printf "REQUEST-BYTES %d\\n", $rdx
x/s $rsi
printf "BUFFER-ADDRESS %#lx\\n", $rsi
python print('MAPS-BEGIN'); print(open('/proc/%d/maps' % gdb.selected_inferior().pid).read()); print('MAPS-END')
bt 40
kill
end
continue
"""
    # run under the lab's server so the connection succeeds
    with tempfile.NamedTemporaryFile("w", suffix=".gdb", delete=False) as f:
        f.write("set debuginfod enabled off\nset pagination off\nset startup-with-shell off\n" + script)
        name = f.name
    cmd = [os.path.join(HERE, "with-server.sh"), "gdb", "-batch", "-x", name, "--args", curl, "-s"] + extra + [port_url]
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=300).stdout
    os.unlink(name)
    m = re.search(r"REQUEST-BYTES (\d+)\n[^\n]*?:\s+(\".*\")\n", out)
    print(f"sendto was asked to send {m.group(1)} bytes:")
    print("  " + m.group(2))
    syms = dict((a, s) for a, s, n in curlkey.text_symbols())
    addr = int(re.search(r"BUFFER-ADDRESS (0x[0-9a-f]+)", out).group(1), 16)
    where = "?"
    maps = out.split("MAPS-BEGIN")[1].split("MAPS-END")[0]
    for mm in re.finditer(r"^([0-9a-f]+)-([0-9a-f]+) \S+ \S+ \S+ \S+\s*(\S*)$", maps, re.M):
        if int(mm.group(1), 16) <= addr < int(mm.group(2), 16):
            where = mm.group(3) or "[anonymous]"
    print(f"the bytes are in memory that gdb labels: {where}")
    print("who called it (innermost first):")
    for f in chain(out[m.end():]):
        print(f"  {f[0]:<28} +{f[2]:#06x}  (function starts at {f[1]:#x}, {syms[f[1]]} bytes)")
