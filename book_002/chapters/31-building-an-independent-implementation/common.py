"""common.py - run a tabfmt implementation on a case: (argv, stdin bytes, optional files) -> (status, stdout, stderr)."""
import os
import shlex
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, "out", "tabfmt")
IMPL = [sys.executable, "-I", os.path.join(HERE, "impl", "tabfmt.py")]
IMPL_V1 = [sys.executable, "-I", os.path.join(HERE, "impl", "tabfmt_v1.py")]


def command(spec):
    """A command is a path or a string such as 'python3 impl/tabfmt.py'; relative paths are relative to this directory."""
    if isinstance(spec, (list, tuple)):
        return list(spec)
    parts = shlex.split(spec)
    parts[-1] = parts[-1] if os.path.isabs(parts[-1]) else os.path.join(HERE, parts[-1])
    return parts


def run(cmd, argv, stdin=b"", cwd=None, timeout=20):
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LC_ALL": "C.UTF-8"}
    p = subprocess.run(command(cmd) + list(argv), input=stdin, capture_output=True, cwd=cwd, env=env, timeout=timeout)
    return p.returncode, p.stdout, p.stderr


def workdir():
    """A scratch directory holding the files that cases refer to by name: 'a.tsv', 'dir/' (a directory); 'missing' does not exist."""
    d = tempfile.mkdtemp(prefix="tabfmt-")
    with open(os.path.join(d, "a.tsv"), "wb") as f:
        f.write(b"x\ty\nlonger\t1\n")
    os.mkdir(os.path.join(d, "dir"))
    return d
