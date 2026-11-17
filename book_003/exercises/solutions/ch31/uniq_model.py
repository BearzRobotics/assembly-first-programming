"""uniq_model.py: the specification of zuniq (the independent challenge) as a program, in the style of the chapter's model.py."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "31-project-unix-utility-suite"))
import model


def zuniq(args, stdin, files):
    try:
        opts, operands = model.parse("zuniq", {"c": ("count", False), "d": ("repeated", False), "i": ("ignore-case", False)}, args)
    except model.Usage as e:
        return model.usage_error("zuniq", e)
    names = [o for o, _ in opts]
    if "help" in names:
        return model.help_text("zuniq"), "", 0
    if len(operands) > 1:
        return b"", f"zuniq: extra operand '{operands[1]}'\nTry 'zuniq --help' for more information.\n", 2
    src = operands[0] if operands else "-"
    d = model.read(src, files, stdin)
    if d is None:
        return b"", f"zuniq: {src}: No such file or directory\n", 1
    lines = d.split(b"\n")
    if lines and lines[-1] == b"":
        lines.pop()
    out, i = bytearray(), 0
    key = (lambda x: x.lower()) if "ignore-case" in names else (lambda x: x)
    while i < len(lines):
        j = i + 1
        while j < len(lines) and key(lines[j]) == key(lines[i]):
            j += 1
        if not ("repeated" in names and j - i < 2):
            out += (b"%7d " % (j - i) if "count" in names else b"") + lines[i] + b"\n"
        i = j
    return bytes(out), "", 0


model.TOOLS["zuniq"] = zuniq
