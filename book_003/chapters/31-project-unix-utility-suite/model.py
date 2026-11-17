"""model.py: the specification of the four utilities as a program. accept.py asks it what each command must print.

Every function takes the argument list (the words after the program's name), the standard input (in a one-element list) and a dict of files
(name -> bytes) and returns (stdout, stderr, status) as (bytes, str, int). It follows README section 31.2 line by line;
where the README says "not specified" this model has no case, and accept.py has no test for it."""
import re

WORD = re.compile(rb"[^ \t\n\v\f\r]+")        # a word: a run of bytes that are not white space


class Usage(Exception):
    def __init__(self, msg):
        self.msg = msg


def parse(name, table, args):
    """table: {'n': ('number', False), 'c': ('bytes', True)} short -> (long, takes_argument). Returns (options, operands) where
    options is a list of (long_name, argument)."""
    longs = {v[0]: (k, v[1]) for k, v in table.items()}
    opts, operands, i, only = [], [], 0, False
    while i < len(args):
        a = args[i]
        i += 1
        if only or len(a) < 2 or a[0] != "-":
            operands.append(a)
        elif a == "--":
            only = True
        elif a.startswith("--"):
            key, eq, val = a[2:].partition("=")
            if key == "help" and not eq:
                opts.append(("help", None))
            elif key in longs:
                takes = longs[key][1]
                if not takes and eq:
                    raise Usage(f"option '--{key}' doesn't allow an argument")
                if takes and not eq:
                    if i >= len(args):
                        raise Usage(f"option '--{key}' requires an argument")
                    val = args[i]
                    i += 1
                opts.append((key, val if takes else None))
            else:
                raise Usage(f"unrecognized option '--{key}'")
        else:
            j = 1
            while j < len(a):
                c = a[j]
                j += 1
                if c not in table:
                    raise Usage(f"invalid option -- '{c}'")
                long, takes = table[c]
                if not takes:
                    opts.append((long, None))
                    continue
                if j < len(a):
                    opts.append((long, a[j:]))
                elif i < len(args):
                    opts.append((long, args[i]))
                    i += 1
                else:
                    raise Usage(f"option requires an argument -- '{c}'")
                break
    return opts, operands


def usage_error(name, e):
    return b"", f"{name}: {e.msg}\nTry '{name} --help' for more information.\n", 2


def help_text(name):
    return f"Usage: {name} ".encode()


def read(src, files, stdin):
    """The bytes of a source; None if it does not exist (the caller prints the message). Standard input can be read only
    once: a second `-` finds it at its end. `stdin` is a one-element list so that the first read can empty it."""
    if src == "-":
        data, stdin[0] = stdin[0], b""
        return data
    return files.get(src)


def zcat(args, stdin, files):
    try:
        opts, operands = parse("zcat", {"n": ("number", False), "s": ("squeeze-blank", False)}, args)
    except Usage as e:
        return usage_error("zcat", e)
    names = [o for o, _ in opts]
    if "help" in names:
        return help_text("zcat"), "", 0
    number, squeeze = "number" in names, "squeeze-blank" in names
    err, status, data = "", 0, b""
    for f in operands or ["-"]:
        d = read(f, files, stdin)
        if d is None:
            err += f"zcat: {f}: No such file or directory\n"
            status = 1
        else:
            data += d
    if not number and not squeeze:
        return data, err, status
    out, at_start, prev_empty, n = bytearray(), True, False, 0
    for c in data:
        if at_start:
            if c == 10:
                if squeeze and prev_empty:
                    continue
                if number:
                    n += 1
                    out += b"%6d\t" % n
                out.append(10)
                prev_empty = True
                continue
            if number:
                n += 1
                out += b"%6d\t" % n
            at_start, prev_empty = False, False
        out.append(c)
        if c == 10:
            at_start = True
    return bytes(out), err, status


def count_arg(name, what, text):
    if not re.fullmatch(r"[0-9]+", text):
        raise Usage(f"invalid number of {what}: '{text}'")
    return int(text)


def zhead(args, stdin, files):
    try:
        opts, operands = parse("zhead", {"n": ("lines", True), "c": ("bytes", True), "q": ("quiet", False),
                                         "v": ("verbose", False)}, args)
        mode, count, quiet, verbose = "lines", 10, False, False
        for o, v in opts:
            if o == "help":
                return help_text("zhead"), "", 0
            if o in ("lines", "bytes"):
                mode, count = o, count_arg("zhead", o, v)
            elif o == "quiet":
                quiet, verbose = True, False
            elif o == "verbose":
                verbose, quiet = True, False
    except Usage as e:
        if e.msg.startswith("invalid number"):
            return b"", f"zhead: {e.msg}\n", 2
        return usage_error("zhead", e)
    names = operands or ["-"]
    headers = not quiet and (verbose or len(names) > 1)
    out, err, status, first = bytearray(), "", 0, True
    for f in names:
        d = read(f, files, stdin)
        if d is None:
            err += f"zhead: cannot open '{f}' for reading: No such file or directory\n"
            status = 1
            continue
        if headers:
            out += (b"" if first else b"\n") + b"==> " + (b"standard input" if f == "-" else f.encode()) + b" <==\n"
        first = False
        if mode == "bytes":
            out += d[:count]
        else:
            pos = 0
            for _ in range(count):
                nl = d.find(b"\n", pos)
                if nl < 0:
                    pos = len(d)
                    break
                pos = nl + 1
            out += d[:pos]
    return bytes(out), err, status


def zwc(args, stdin, files):
    try:
        opts, operands = parse("zwc", {"l": ("lines", False), "w": ("words", False), "c": ("bytes", False)}, args)
    except Usage as e:
        return usage_error("zwc", e)
    names = [o for o, _ in opts]
    if "help" in names:
        return help_text("zwc"), "", 0
    sel = [n in names for n in ("lines", "words", "bytes")]
    if not any(sel):
        sel = [True, True, True]
    out, err, status = "", "", 0
    total = [0, 0, 0]
    ops = operands or ["-"]

    def row(vals, name):
        s = " ".join(str(v) for v, on in zip(vals, sel) if on)
        return s + (f" {name}" if name is not None else "") + "\n"

    for f in ops:
        d = read(f, files, stdin)
        if d is None:
            err += f"zwc: {f}: No such file or directory\n"
            status = 1
            continue
        words = len(WORD.findall(d))
        vals = [d.count(b"\n"), words, len(d)]
        out += row(vals, f if operands else None)
        total = [a + b for a, b in zip(total, vals)]
    if len(ops) > 1:
        out += row(total, "total")
    return out.encode(), err, status


def zgrep(args, stdin, files):
    try:
        opts, operands = parse("zgrep", {"i": ("ignore-case", False), "v": ("invert-match", False),
                                         "n": ("line-number", False), "c": ("count", False)}, args)
    except Usage as e:
        return usage_error("zgrep", e)
    names = [o for o, _ in opts]
    if "help" in names:
        return help_text("zgrep"), "", 0
    if not operands:
        return b"", "Usage: zgrep [OPTION]... PATTERN [FILE]...\nTry 'zgrep --help' for more information.\n", 2
    pat, ops = operands[0].encode(), operands[1:]
    ic, inv, num, cnt = ("ignore-case" in names, "invert-match" in names, "line-number" in names, "count" in names)
    if ic:
        pat = pat.lower()
    several = len(ops) > 1
    out, err, hit, bad = bytearray(), "", False, False
    for f in ops or ["-"]:
        d = read(f, files, stdin)
        if d is None:
            err += f"zgrep: {f}: No such file or directory\n"
            bad = True
            continue
        prefix = (b"(standard input)" if f == "-" else f.encode()) + b":" if several else b""
        lines = d.split(b"\n")
        if lines and lines[-1] == b"":
            lines.pop()
        sel = 0
        for i, line in enumerate(lines, 1):
            found = pat in (line.lower() if ic else line)
            if found != inv:
                sel += 1
                if not cnt:
                    out += prefix + (b"%d:" % i if num else b"") + line + b"\n"
        if cnt:
            out += prefix + b"%d\n" % sel
        hit = hit or sel > 0
    return bytes(out), err, 2 if bad else (0 if hit else 1)


TOOLS = {"zcat": zcat, "zhead": zhead, "zwc": zwc, "zgrep": zgrep}


def run(tool, args, stdin=b"", files=None):
    return TOOLS[tool](args, [stdin], files or {})
