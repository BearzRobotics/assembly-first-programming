#!/usr/bin/env python3
"""pycdump.py FILE.pyc [--dis FUNCTION | --consts]: read a compiled Python file the way the interpreter does.
The first 16 bytes are the header (magic number, flags, then either a source modification time and size or a hash of the source); the rest is
a `marshal` dump of the module's code object. Nothing here runs the code."""
import dis, importlib.util, marshal, struct, sys, types

data = open(sys.argv[1], "rb").read()
magic, flags = data[:4], struct.unpack("<I", data[4:8])[0]
code = marshal.loads(data[16:])


def walk(c):
    yield c
    for k in c.co_consts:
        if isinstance(k, types.CodeType):
            yield from walk(k)


mode = sys.argv[2] if len(sys.argv) > 2 else "--header"
if mode == "--header":
    print("magic  %s (%s here)" % (magic.hex(), "this interpreter" if magic == importlib.util.MAGIC_NUMBER else "NOT this interpreter"))
    print("flags  %d (%s)" % (flags, "timestamp and size of the source" if flags == 0 else "hash of the source, %s" % ("checked" if flags & 2 else "not checked")))
    print("module code object: %d bytes of bytecode, names %s" % (len(code.co_code), list(code.co_names)))
    print("functions:", ", ".join(c.co_name for c in walk(code) if c is not code))
elif mode == "--consts":
    for c in walk(code):
        print("%s: consts %r" % (c.co_name, [k for k in c.co_consts if not isinstance(k, types.CodeType)]))
elif mode == "--dis":
    name = sys.argv[3]
    dis.dis(next(c for c in walk(code) if c.co_name == name))
