#!/usr/bin/env python3
"""sigtable.py - run sigguess.py over every function of the lab program iface and score it against the source.

    python3 sigtable.py [--curl] [--verbose]        --curl: the same on fifteen functions of the stripped curl

The program is the STRIPPED iface; its function boundaries come from the symbol build (Chapter 11 §11.2 found boundaries
without symbols; here they are given, so that only the prototype guessing is tested). TRUTH is iface.c, read once and typed in."""
import os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sigguess

HERE = os.path.dirname(os.path.abspath(__file__))
# name: (kinds of the arguments in the order of the source, kind of the result)
TRUTH = {
    "add3": (["int", "int", "int"], "int"),
    "scale": (["long", "int"], "long"),
    "parity": (["int"], "int"),
    "first_upper": (["ptr"], "byte"),
    "fill": (["ptr", "int", "int"], "void"),
    "mix": (["float", "float", "int"], "float"),
    "count_neg": (["ptr", "long"], "int"),
    "dist2": (["ptr", "ptr"], "int"),
    "is_pow2": (["int"], "byte"),
    "apply": (["ptr", "int"], "int"),
    "walk": (["ptr", "long", "ptr", "ptr"], "void"),
    "sum7": (["long"] * 7, "long"),
    "run_op": (["ptr", "int", "int", "int"], "int"),
}


# the same test on code that was NOT used to tune the guesser: public functions of libcurl and the tool, truth from curl's headers
CURL_TRUTH = {
    "curl_url": ([], "ptr"),
    "curl_url_set": (["ptr", "int", "ptr", "int"], "int"),
    "curl_url_get": (["ptr", "int", "ptr", "int"], "int"),
    "curl_url_cleanup": (["ptr"], "void"),
    "curl_easy_init": ([], "ptr"),
    "curl_easy_cleanup": (["ptr"], "void"),
    "curl_easy_perform": (["ptr"], "int"),
    "curl_easy_strerror": (["int"], "ptr"),
    "curl_slist_append": (["ptr", "ptr"], "ptr"),
    "curl_multi_perform": (["ptr", "ptr"], "int"),
    "curl_version": ([], "ptr"),
    "curl_version_info": (["int"], "ptr"),
    "tool_write_cb": (["ptr", "long", "long", "ptr"], "long"),
    "tool_progress_cb": (["ptr", "long", "long", "long", "long"], "int"),
    "Curl_http": (["ptr", "ptr"], "int"),
}


def arg_class(text):
    if text.startswith("pointer"):
        return "ptr"
    if text.startswith("32-bit"):
        return "int"
    if text.startswith("64-bit"):
        return "word"          # a 64-bit integer or a pointer: the callee does not say which
    if text.startswith("floating"):
        return "float"
    if text.startswith("byte"):
        return "byte"
    return "stack"             # an argument passed on the stack: the seventh and later


def matches(g, t):
    if t == "ptr":
        return g in ("ptr", "word")
    if t == "long":
        return g in ("word", "stack")
    return g == t


CURL = "--curl" in sys.argv
if CURL:
    sys.path.insert(0, os.path.join(HERE, "..", "10-following-data-through-a-program"))
    import curlkey
    prog = curlkey.STRIPPED
    syms = {n: (a, s) for a, s, n in curlkey.text_symbols()}
    TRUTH = CURL_TRUTH
else:
    syms = {}
    for l in subprocess.run(["nm", "-S", os.path.join(HERE, "out", "iface_key")], capture_output=True, text=True).stdout.splitlines():
        p = l.split()
        if len(p) == 4 and p[2] in "tT":
            syms[p[3]] = (int(p[0], 16), int(p[1], 16))
    prog = os.path.join(HERE, "out", "iface")
verbose = "--verbose" in sys.argv
right_args = right_ret = 0
print(f"{"function":<19} {'arguments':<10} {'result':<12} what the guesser said")
for name, (targs, tret) in TRUTH.items():
    addr, size = syms[name]
    args, ret = sigguess.analyse(prog, addr, size)
    ev, ncalls = sigguess.caller_evidence(prog, addr)
    classes = [arg_class(a) for a in args]
    # arguments: the count must be right and each kind compatible (float arguments come after the integer ones in the guess)
    ints = [c for c in classes if c != "float"]
    floats = [c for c in classes if c == "float"]
    t_ints = [k for k in targs if k != "float"]
    t_floats = [k for k in targs if k == "float"]
    ok_args = len(ints) == len(t_ints) and len(floats) == len(t_floats) and all(matches(g, t) for g, t in zip(ints, t_ints))
    # result: callers settle it when they read one; otherwise the callee's own evidence
    # a result counts as used if at least half of the direct callers read it (one caller that happens to read eax proves little)
    used = sum(ev.values()) * 2 >= ncalls if ncalls else False
    if ret.startswith("floating") or ("xmm0" in ev and used):
        gret = "float"
    elif ncalls and not used:
        gret = "void"
    elif ev:
        regs = {r for r in ev}
        gret = "byte" if "al" in regs and "eax" not in regs or regs == {"al", "eax"} else ("int" if "eax" in regs else "long")
    elif ret.startswith("whatever"):
        gret = "?"
    else:
        gret = "void" if ret.startswith("void") else {"a 32-bit": "int", "a 64-bit": "long", "a byte": "byte"}.get(ret[:8], "?")
    ok_ret = gret == tret or (gret == "long" and tret in ("long", "ptr"))
    right_args += ok_args
    right_ret += ok_ret
    print(f"{name:<19} {"right" if ok_args else 'WRONG':<10} {'right' if ok_ret else 'WRONG':<12} {len(args)} args; result {gret}" + (f"  [{sigguess.describe(prog, addr, size, callers=True)}]" if verbose else ""))
print(f"{right_args} of {len(TRUTH)} argument lists and {right_ret} of {len(TRUTH)} results recovered correctly")
