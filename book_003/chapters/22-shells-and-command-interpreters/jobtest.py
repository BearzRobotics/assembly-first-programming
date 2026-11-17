#!/usr/bin/env python3
"""jobtest.py - drive an interactive zish on a pseudo-terminal and check job control: a background job, Ctrl-Z, jobs, bg, fg,
Ctrl-C, and that Ctrl-C does not kill the shell. A pty (pty.fork) gives zish a controlling terminal, which is the only thing
that makes it interactive; the exchange is deterministic enough to pin (process ids are replaced by <pid>).

  jobtest.py [--zish PATH] [--show]       --show prints the transcript (for the chapter); without it the checks are made."""
import os, pty, re, select, sys, time, signal, argparse

HERE = os.path.dirname(os.path.abspath(__file__))
STEPS = [
    # (what to send, regex that must appear in the output, does the shell print a prompt afterwards?)
    ("sleep 30 &", r"\[1\] <pid>", True),
    ("jobs", r"\[1\]\+  Running  sleep 30 &", True),
    ("kill %1", r"", True),
    ("", r"\[1\]\+  Exit 143  sleep 30", True),    # an empty line: the shell reports finished jobs before the next prompt
    ("sleep 30", None, False),                          # a foreground job; Ctrl-Z stops it
    ("\x1a", r"\[1\]\+  Stopped  sleep 30", True),
    ("jobs", r"\[1\]\+  Stopped  sleep 30", True),
    ("bg", r"\[1\]\+ sleep 30 &", True),
    ("jobs", r"\[1\]\+  Running  sleep 30 &", True),
    ("fg", r"sleep 30", False),                         # the job comes back to the foreground; Ctrl-C ends it
    ("\x03", None, True),
    ("echo status=$?", r"status=130", True),
    ("echo shell-still-alive", r"\nshell-still-alive", True),
    ("exit", None, False),
]


def read_until(fd, pattern, timeout=8.0):
    buf = b""
    end = time.time() + timeout
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.1)
        if r:
            try:
                chunk = os.read(fd, 4096)
            except OSError:
                break
            if not chunk:
                break
            buf += chunk
            if re.search(pattern, buf.decode(errors="replace")):
                return buf.decode(errors="replace")
    return buf.decode(errors="replace")


def session(zish):
    pid, fd = pty.fork()
    if pid == 0:
        os.environ["LC_ALL"] = "C"
        os.execv(zish, [zish])
    transcript = [read_until(fd, r"zish\$ $")]
    ok = True
    for send, expect, prompt in STEPS:
        if send == "":
            time.sleep(0.4)                          # the job needs a moment to die after `kill`
        if send in ("\x1a", "\x03"):
            time.sleep(0.3)                          # let the foreground job get going before the key press
            os.write(fd, send.encode())
        else:
            os.write(fd, (send + "\n").encode())
        pattern = (r"(?s)" + (expect.replace("<pid>", r"\d+") if expect else "") + (r".*zish\$ $" if prompt else "")) if (expect or prompt) else r"."
        if send == "exit":
            pattern = r"."
        out = read_until(fd, pattern)
        if expect and not re.search(expect.replace("<pid>", r"\d+"), out):
            ok = False
        transcript.append(out)
    try:
        os.close(fd)
    except OSError:
        pass
    try:
        _, status = os.waitpid(pid, 0)
    except ChildProcessError:
        status = 0
    return "".join(transcript), ok, status


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--zish", default=os.path.join(HERE, "zig-out", "bin", "zish"))
    ap.add_argument("--show", action="store_true")
    a = ap.parse_args()
    text, ok, status = session(os.path.abspath(a.zish))
    clean = re.sub(r"\[(\d+)\] \d+", r"[\1] <pid>", text.replace("\r\n", "\n").replace("\r", ""))
    clean = clean.replace("\x1a", "^Z").replace("\x03", "^C")
    if a.show:
        print(clean.rstrip("\n"))
        return 0
    if not ok:
        print("FAIL: a step did not produce its expected output\n" + clean)
        return 1
    print("pass: job control on a pty (background, Ctrl-Z, jobs, bg, fg, Ctrl-C)")
    return 0


sys.exit(main())
