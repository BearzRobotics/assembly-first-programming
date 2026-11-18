# check_controls.py - the CONTROLS of Chapter 19: four copies of the library, each with one deliberate bug, must be CAUGHT by the
# same inputs the tests use. A test that cannot fail proves nothing. (The binaries are made by `make test`.)
import subprocess, sys


def run(exe, text):
    try:
        return subprocess.run([exe], input=text, capture_output=True, text=True, timeout=10).stdout
    except subprocess.TimeoutExpired:
        return "<hang>"      # a bug that loops forever is caught too


def model(script, text):
    return subprocess.run([sys.executable, "-I", script], input=text, capture_output=True, text=True).stdout


def fuzz(name, n, seed):
    return subprocess.run([sys.executable, "-I", name, str(n), str(seed)], capture_output=True, text=True).stdout


arena_in = fuzz("fuzz_arena.py", 3000, 1)
pool_in = fuzz("fuzz_pool.py", 4000, 1)
failed = 0
for exe, text, script, what in [
    ("./ctl_arena_noalign", arena_in, "model_arena.py", "arena without the alignment rounding: the cursor is not a multiple of the alignment"),
    ("./ctl_arena_nobound", arena_in, "model_arena.py", "arena without the capacity check: it hands out memory past the end"),
    ("./ctl_pool_nobump", pool_in, "model_pool.py", "pool whose free does not bump the generation: stale handles stay valid"),
    ("./ctl_pool_nocheck", pool_in, "model_pool.py", "pool whose get does not compare generations: stale handles are accepted"),
]:
    caught = run(exe, text) != model(script, text)
    print(("pass  control caught: " if caught else "FAIL  control NOT caught: ") + what)
    failed += not caught
sys.exit(1 if failed else 0)
