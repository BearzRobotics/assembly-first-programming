#!/usr/bin/env python3
"""hexlog.py LOG - a recproxy.py log with each message as hex bytes (client to server '>', server to client '<'): the form to stare at."""
import ast
import sys

for line in open(sys.argv[1]):
    tag, n, rest = line.split(" ", 2)
    data = ast.literal_eval(rest.strip())
    print(("> " if tag == "C>S" else "< ") + data.hex(" "))
