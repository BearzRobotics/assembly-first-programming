"""Check that URLs cited in chapters/, appendices/, and reference/ resolve, and that #fragments exist.

Sites known to return 403 to scripts are reported as 'blocked', not as failures.
Run from the repository root: make check-links
"""
import glob, re, subprocess

BLOCKED = ("intel.com", "gitlab.com", "gnu.org")
files = glob.glob("chapters/*/README.md") + glob.glob("reference/*.md") + glob.glob("appendices/*.md")
urls = {}
for f in files:
    text = open(f, encoding="utf-8").read()
    for u in re.findall(r"\]\((https?://[^)\s]+)\)", text):
        urls.setdefault(u, f)

cache, failed = {}, 0
for u in sorted(urls):
    base, _, frag = u.partition("#")
    if base not in cache:
        # Big files (the Intel PDF): ask for the first bytes only; 206 means "partial content", i.e. it exists.
        big = base.endswith(".pdf") or "getContent" in base
        extra = ["-r", "0-1023"] if big else []
        r = subprocess.run(["curl", "-s", "-L", "-m", "30", "-A", "Mozilla/5.0", *extra, "-w", "\n%{http_code}", base],
                           capture_output=True)
        body = r.stdout.decode("utf-8", "replace")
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
raise SystemExit(1 if failed else 0)
