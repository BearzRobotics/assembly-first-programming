#!/usr/bin/env python3
"""range_model.py - the behavioural specification of curl's -r option (spec/curl-range-spec.md) as an executable model.

predict(args, kind, size) -> dict of what the tool does, for the command line `curl -s -S ARGS... URL`:
   kind "http": {"range_headers": [lines], "range_position": "after-host" | "last" | None, "status": int, "stderr": [lines]}
   kind "file": {"stdout": bytes, "status": int, "stderr": [lines]}     (the file holds bytes 0123456789abcdefghij... of length SIZE)
Returns None when the specification says the behaviour is UNSPECIFIED for that input (the random tests skip those).
The model is deliberately a *second* program: it is written from the rule table, never from the tool's code, and `speccheck.py --model`
and `speccheck.py --random` check it against the real tool. The rule numbers in comments are those of the specification."""
import re

DATA = b"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
MSG33 = "curl: (33) Requested range was not delivered by the server"
MSG36_START = "curl: (36) failed to resume file:// transfer"
MSG36_SUFFIX = "curl: (36) Could not resume download"


def blank(name):
    """R5: the option is named as it was typed"""
    return [f"curl: option {name}: blank argument where content is expected", "curl: try 'curl --help' for more information"]


def parse_cli(args):
    """-> (ranges given by -r/--range in order, custom Range headers from -H) or raises ValueError for 'blank argument'"""
    ranges, custom = [], []
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-r", "--range"):
            if args[i + 1] == "":
                raise ValueError(a)                                     # R5 (the name as typed)
            ranges.append(args[i + 1])
            i += 2
        elif a == "-H":
            if args[i + 1].lower().startswith("range:"):
                custom.append(args[i + 1])
            i += 2
        else:
            i += 1
    return ranges, custom


def header_value(arg):
    """R2, R3, R21, R22: the text after `bytes=`"""
    m = re.match(r"[0-9]+", arg)
    if m and int(m.group(0)) <= 2 ** 63 - 1 and not arg[m.end():].startswith("-"):
        return str(int(m.group(0))) + "-"                                # R3 (a lone number), R21 (the rest is dropped)
    return arg                                                           # R2 (unchanged), R22 (too large), R4 (no number at the start)


def predict_http(args):
    try:
        ranges, custom = parse_cli(args)
    except ValueError as e:
        return {"range_headers": [], "range_position": None, "status": 2, "stderr": blank(str(e))}   # R5
    if custom:
        return {"range_headers": custom[-1:] if len(custom) == 1 else custom, "range_position": "last", "status": 0, "stderr": []}   # R9, R10
    if not ranges:
        return {"range_headers": [], "range_position": None, "status": 0, "stderr": []}
    return {"range_headers": ["Range: bytes=" + header_value(ranges[-1])], "range_position": "after-host", "status": 0, "stderr": []}   # R1, R6


def parse_file_range(v):
    """R12-R15: -> ("from", A) | ("span", A, B) | ("suffix", S) | None (error 33) ; None-like 'unspec' is signalled by raising KeyError"""
    m = re.match(r"(\d*)", v)
    a, rest = m.group(1), v[m.end():]
    if rest.startswith("-"):
        b = re.match(r"\d*", rest[1:]).group(0)
        if a == "":
            if b == "":
                return ("from", 0)                                       # R23: a lone minus is the whole file
            if int(b) == 0:
                return None                                              # R15: -0
            return ("suffix", int(b))                                    # R14
        if b == "":
            return ("from", int(a))                                      # R13
        return ("span", int(a), int(b)) if int(b) >= int(a) else None    # R12, R15
    if a != "":
        return ("from", int(a))                                          # R3 (and "3 -5": digits then something else)
    return None                                                          # R15: no number at all


def predict_file(args, size):
    try:
        ranges, _ = parse_cli(args)
    except ValueError as e:
        return {"stdout": b"", "status": 2, "stderr": blank(str(e))}
    data = DATA[:size] if size <= len(DATA) else (DATA * (size // len(DATA) + 1))[:size]
    if not ranges:
        return {"stdout": data, "status": 0, "stderr": []}
    v = header_value(ranges[-1])
    if re.search(r"\d{19,}", v):
        return None                                                      # overflow: unspecified (observed 33, not relied on)
    parsed = parse_file_range(v)
    if parsed is None:
        return {"stdout": b"", "status": 33, "stderr": [MSG33]}
    if parsed[0] == "suffix":
        s = parsed[1]
        if s > size + 1:
            return {"stdout": b"", "status": 36, "stderr": [MSG36_SUFFIX]}   # R14
        return {"stdout": data[max(0, size - s):], "status": 0, "stderr": []}
    a = parsed[1]
    if a > size:
        return {"stdout": b"", "status": 36, "stderr": [MSG36_START]}        # R12, R13
    if parsed[0] == "from":
        return {"stdout": data[a:], "status": 0, "stderr": []}
    return {"stdout": data[a:parsed[2] + 1], "status": 0, "stderr": []}


def predict(args, kind, size=20):
    return predict_http(args) if kind == "http" else predict_file(args, size)
