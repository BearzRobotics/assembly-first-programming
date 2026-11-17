#!/usr/bin/env python3
"""signals.py - what a process crash loses, and what a graceful shutdown keeps (section 27.8).

Ten puts are sent to `kvlog serve --commit-every 4`; after the tenth reply a signal arrives.
  SIGTERM: the server flushes what it holds and exits 0, so all ten records are in the file.
  SIGKILL: nothing runs; the two operations still in the server's own buffer are gone, the eight flushed ones are there.
(Killing the process is not a power cut: the kernel keeps the bytes that were already written, synced or not.)
"""
import os
import signal
import subprocess
import sys
import tempfile

KVLOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "zig-out", "bin", "kvlog")


def trial(sig, commit_every):
    path = tempfile.mktemp(prefix="signals-")
    p = subprocess.Popen([KVLOG, "serve", path, "--commit-every", str(commit_every)],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
    assert p.stdout.readline() == "ready\n"
    for i in range(10):
        p.stdin.write(f"put key{i} value{i}\n")
        p.stdin.flush()
        assert p.stdout.readline() == "ok\n"
    p.send_signal(sig)
    rest = p.stdout.read()
    status = p.wait(timeout=30)
    dump = subprocess.run([KVLOG, "dump", path], capture_output=True, text=True).stdout
    os.unlink(path)
    return status, rest.strip(), len(dump.splitlines())


def main():
    status, rest, n = trial(signal.SIGTERM, 4)
    print(f"SIGTERM: exit status {status}, server said {rest!r}, {n} records in the file")
    status, rest, n = trial(signal.SIGKILL, 4)
    print(f"SIGKILL: exit status {status}, server said {rest!r}, {n} records in the file")
    status, rest, n = trial(signal.SIGKILL, 1)
    print(f"SIGKILL with --commit-every 1: {n} records in the file")
    return 0


if __name__ == "__main__":
    sys.exit(main())
