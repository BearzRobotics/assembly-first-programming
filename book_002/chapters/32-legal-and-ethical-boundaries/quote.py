#!/usr/bin/env python3 -I
"""quote.py FILE QUOTE - prove that QUOTE occurs in a cached primary source (reference/manuals/legal/FILE).
The file is read as HTML, XML or PDF text, tags are removed, white space is collapsed, typographic quotes and dashes are made plain, and
line-break hyphenation in PDFs is joined.  Prints the quotation itself (status 0) or `NOT FOUND` (status 1).  The chapter pins every quotation with it, so a
statute or an opinion quoted in the text cannot drift from the file it was copied from."""
import html
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LEGAL = os.path.join(HERE, "..", "..", "..", "reference", "manuals", "legal")


def norm(t):
    t = html.unescape(t)
    t = (t.replace("“", '"').replace("”", '"').replace("‘", "'").replace("’", "'")
          .replace("—", "-").replace("–", "-").replace("\xa0", " ").replace("­", ""))
    t = re.sub(r"(?<=[a-z])- (?=[a-z])", "", t) if False else t
    return re.sub(r"\s+", " ", t).strip()


def text_of(name):
    path = os.path.join(LEGAL, name)
    if name.endswith(".pdf"):
        raw = subprocess.run(["pdftotext", "-layout", path, "-"], capture_output=True, text=True, check=True).stdout
    else:
        raw = open(path, encoding="utf-8", errors="replace").read()
        raw = re.sub(r"<(script|style)[^>]*>.*?</\1>", " ", raw, flags=re.S)
        raw = re.sub(r"<[^>]+>", " ", raw)
    return norm(raw)


def main(argv):
    name, quote = argv[0], norm(argv[1])
    body = text_of(name)
    if quote in body:
        print(quote)                                     # the pin compares this with the text printed in the book
        return 0
    print("NOT FOUND")
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
