"""Check that URLs cited in chapters/, appendices/, and reference/ resolve, and that #fragments exist.

Sites known to return 403 to scripts are reported as 'blocked', not as failures.
Run from the repository root: make check-links
"""
import glob, re, subprocess, time

BLOCKED = ("intel.com", "gitlab.com", "gnu.org", "wiki.osdev.org", "developer.arm.com")
files = glob.glob("chapters/*/README.md") + glob.glob("reference/*.md") + glob.glob("appendices/*.md")
urls = {}
for f in files:
    text = open(f, encoding="utf-8").read()
    for u in re.findall(r"\]\((https?://(?:[^()\s]|\([^()\s]*\))+)\)", text):
        urls.setdefault(u, f)

cache, failed = {}, 0
for u in sorted(urls):
    base, _, frag = u.partition("#")
    if base not in cache:
        # Big files (the Intel PDF): ask for the first bytes only; 206 means "partial content", i.e. it exists.
        big = base.endswith(".pdf") or "getContent" in base
        extra = ["-r", "0-1023"] if big else []
        for attempt in range(3):  # GitHub throttles with 503: retry after a pause
            r = subprocess.run(["curl", "-s", "-L", "-m", "30", "-A", "Mozilla/5.0", *extra, "-w", "\n%{http_code}", base],
                               capture_output=True)
            body = r.stdout.decode("utf-8", "replace")
            if body.rsplit("\n", 1)[-1] != "503":
                break
            time.sleep(5)
        cache[base] = (body.rsplit("\n", 1)[-1], body)
    code, body = cache[base]
    if code == "206":
        code = "200"
    if code != "200" and any(b in base for b in BLOCKED):
        print(f"blocked  {code}  {u}")
    elif code != "200" or (frag and f'id="{frag}"' not in body):
        print(f"FAIL     {code}  {u}  (cited in {urls[u]})")
        failed += 1
print(f"{len(urls)} links checked, {failed} failed")

# Cross-references to appendix sections ("§C.4", "Appendix D §D.2") must match a real heading.
import os
headings = {}
for f in glob.glob("appendices/*.md"):
    letter = os.path.basename(f)[0]
    for line in open(f, encoding="utf-8"):
        m = re.match(r"#{2,4}\s+(" + letter + r"\.[0-9]+(?:\.[0-9]+)?)\b", line)
        if m:
            headings.setdefault(letter, set()).add(m.group(1))
bad_refs = 0
for f in glob.glob("chapters/*/README.md") + glob.glob("appendices/*.md") + glob.glob("reference/*.md"):
    text = open(f, encoding="utf-8").read()
    for m in re.finditer(r"§([A-H]\.[0-9]+(?:\.[0-9]+)?)", text):
        ref = m.group(1)
        if ref not in headings.get(ref[0], set()):
            print(f"BAD REF  §{ref}  (in {f})")
            bad_refs += 1
total_refs = sum(len(v) for v in headings.values())
print(f"appendix cross-references checked against {total_refs} appendix headings, {bad_refs} bad")
failed += bad_refs
raise SystemExit(1 if failed else 0)
