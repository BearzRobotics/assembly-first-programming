#!/usr/bin/env python3
"""Chapter 3, exercise 4: print the entry point and the number of sections of an ELF file, using identify.py's own functions.

    python3 ex4-entry-and-sections.py FILE
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "03-identifying-an-executable"))
import identify  # noqa: E402

data = open(sys.argv[1], "rb").read()
h = identify.elf_header(data)
print(f"entry point: {h['entry']:#x}")
print(f"sections:    {h['shnum']}")
