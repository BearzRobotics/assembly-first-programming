#!/usr/bin/env python3 -I
"""check_ch32.py - re-derives the solutions of Chapter 32: every quotation in the answer files (the ```quotes blocks) is looked up in the cached
primary texts, the licence reading of exercise 3 is checked against curl's COPYING, and the files have the structure the exercises ask for."""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "32-legal-and-ethical-boundaries"))
sys.path.insert(0, CH)
import quote

failed = 0


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        print("      " + str(detail)[:300])


# every quotation in every answer file
n = 0
for path in sorted(glob.glob(os.path.join(HERE, "*.md"))):
    body = open(path).read()
    for block in re.findall(r"```quotes\n(.*?)```", body, flags=re.S):
        for line in block.strip().splitlines():
            f, text = (x.strip() for x in line.split("|", 1))
            n += 1
            if quote.norm(text) not in quote.text_of(f):
                check(False, "%s: quotation not found in %s" % (os.path.basename(path), f), text)
check(n >= 24, "%d quotations in the answer files are all found in the cached texts" % n)

# ex1: six conditions
ex1 = open(os.path.join(HERE, "ex1-answer.md")).read()
check(all(("| 6(%d)(%s) |" % (a, b)) in ex1 for a, b in [(1, "a"), (1, "b"), (1, "c"), (2, "a"), (2, "b"), (2, "c")]), "ex1: the six rows of Article 6 are present")
check("**not verified**" in ex1, "ex1: it says what it did not verify")

# ex2: six scenarios, each with a stated lawyer column
ex2 = open(os.path.join(HERE, "ex2-answer.md")).read()
rows = [l for l in ex2.splitlines() if re.match(r"^\| [A-F] \|", l)]
check(len(rows) == 6 and all(l.count("|") == 6 for l in rows), "ex2: six scenarios with five columns each")
check(all(re.search(r"31\.\d", l) for l in rows), "ex2: every scenario points at sections of the chapter")
check(not re.search(r"\b(is|are) (legal|illegal|lawful|unlawful)\b", ex2), "ex2: no scenario is declared legal or illegal")

# ex3: the licence
cop = os.path.join(CH, "..", "..", "case-study", "src", "curl-8.23.0", "COPYING")
if os.path.exists(cop):
    t = re.sub(r"\s+", " ", open(cop).read())
    for phrase in ["Permission to use, copy, modify, and distribute this software for any purpose with or without fee",
                   "provided that the above copyright notice and this permission notice appear in all copies",
                   "WITHOUT WARRANTY OF ANY KIND",
                   "the name of a copyright holder shall not be used in advertising or otherwise to promote the sale, use or other dealings in this Software without prior written authorization of the copyright holder"]:
        check(phrase in t, "ex3: COPYING contains: " + phrase[:60])
    check("reverse" not in t.lower(), "ex3: the word 'reverse' does not appear in COPYING")
else:
    print("skip  ex3: the case study's source is not unpacked (make -C book_002/case-study)")

# ex4: the report
ex4 = open(os.path.join(HERE, "ex4-answer.md")).read()
check(all(("## %d. " % i) in ex4 for i in range(1, 9)), "ex4: the report has the eight sections of the template")
check("What I did not do" in ex4 and "| date | event |" in ex4, "ex4: it says what was not done and has a timeline")
check("```" not in ex4.split("# Vulnerability report")[1] and not re.search(r"[0-9a-fA-F]{32,}", ex4), "ex4: no code block and no payload bytes in the report")

# ex5: the record
rec = open(os.path.join(CH, "..", "31-building-an-independent-implementation", "records", "tabfmt-v2.md")).read()
ex5 = open(os.path.join(HERE, "ex5-answer.md")).read()
check("describe the procedure, not independent evidence" in rec and "describe the procedure, not independent evidence" in ex5, "ex5: the record's own sentence is quoted correctly")
check(len(re.findall(r"sha256 `[0-9a-f]{64}`", rec)) == 5, "ex5: the record names five files by sha256")

# the memo and the templates
memo = open(os.path.join(HERE, "challenge-memo.md")).read()
check(all(("## %d. " % i) in memo for i in range(1, 9)), "challenge: the memo has the eight sections of the template")
for t in ("disclosure-template.md", "scoping-memo-template.md"):
    body = open(os.path.join(CH, t)).read()
    check(len(re.findall(r"^## \d\. ", body, flags=re.M)) == 8, t + " has eight numbered sections")

# the cached texts the chapter relies on are in the manifest with a licence status
man = open(os.path.join(CH, "..", "..", "..", "reference", "manuals", "MANIFEST.md")).read()
for name in ["us-17usc1201.htm", "us-17usc117.htm", "us-17usc107.htm", "us-18usc1030.htm", "us-37cfr201.40.xml", "doj-cfaa-policy-2022.html",
             "uk-cdpa-1988-s50B.html", "eu-directive-2009-24.xhtml", "van-buren-v-united-states-2021.pdf", "sega-v-accolade-1992.html"]:
    check("legal/" + name in man, "manifest: legal/%s is listed" % name)

print("FAILED: %d" % failed if failed else "pass")
sys.exit(1 if failed else 0)
