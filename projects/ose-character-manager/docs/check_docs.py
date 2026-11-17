# check_docs.py - the documentation must agree with the program. Fails if the man page or README drift from the code.
#   * the man page is valid roff (groff -ww reports nothing) and has the sections man-pages(7) asks for
#   * every key in the program's menu is documented as a menu key in the man page
#   * every key of the save format (read from the program's own key_table) appears in the man page
#   * the exit statuses the program really uses are documented
# Usage: python3 -I docs/check_docs.py [STAGE]   (run from the project directory; STAGE defaults to ch26-final and must have
#        `character` built; example-dod/ is the other stage with the same menu and manual page)
import re, subprocess, sys
STAGE = sys.argv[1].strip("/") if len(sys.argv) > 1 else "ch26-final"
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1

PAGE = "docs/ose-character.1"
r = subprocess.run(["groff", "-man", "-ww", "-z", PAGE], capture_output=True, text=True)
check(r.returncode == 0 and r.stderr.strip() == "", "the man page is valid roff (groff -ww is silent)", r.stderr)
text = subprocess.run(["man", "-l", PAGE], capture_output=True, text=True, env={"MANWIDTH": "100", "PATH": "/usr/bin:/bin", "LC_ALL": "C", "MANPAGER": "cat"}).stdout
text = re.sub(r".\x08", "", text)
sections = re.findall(r"^([A-Z][A-Z ]+)$", text, re.M)
check(all(s in sections for s in ["NAME", "SYNOPSIS", "DESCRIPTION", "FILES", "EXIT STATUS", "EXAMPLES", "BUGS", "SEE ALSO"]),
      "the page has NAME, SYNOPSIS, DESCRIPTION, FILES, EXIT STATUS, EXAMPLES, BUGS, SEE ALSO", str(sections))

menu = subprocess.run([f"./{STAGE}/character"], input="q\n", capture_output=True, text=True).stdout
keys = re.findall(r"^([0-9a-z])\) ", menu, re.M)
missing = [k for k in keys if not re.search(r"^\s+" + re.escape(k) + r"(\s{2,}\S|\s*$)", text, re.M)]   # a short tag shares its line with the text
check(len(keys) == (17 if STAGE == "example-dod" else 18) and not missing, f"all {len(keys)} menu keys of the program ({' '.join(keys)}) are documented under MENU", f"undocumented: {missing}")

persist = open(f"{STAGE}/persist.inc").read()
save_keys = re.findall(r'^k_\w+: \.asciz "(\w+)"', persist, re.M)
missing = [k for k in save_keys if not re.search(r"\b" + k + r"\b", text)]
check(len(save_keys) == 12 and not missing, "all 12 save-file keys (read from persist.inc) appear in the man page", f"missing: {missing}")

src = open(f"{STAGE}/character.asm").read() + open(f"{STAGE}/cli.inc").read() + open(f"{STAGE}/debugcheck.inc").read()
statuses = set(re.findall(r"mov\s+edi,\s*(\d+)\s*(?:#.*)?\n\s*syscall", src)) | set(re.findall(r"mov\s+edi,\s*(\d+)\s*(?:#[^\n]*)?\n\s*(?:syscall|jmp)", src))
exit_text = text.split("EXIT STATUS")[1].split("DIAGNOSTICS")[0]
documented = set(re.findall(r"^\s+(\d+)(?:\s{2,}\S|\s*$)", exit_text, re.M))
check({"1", "2", "70"} <= set(statuses) and documented == {"0", "1", "2", "70"}, f"the exit statuses 0, 1, 2, and 70 are documented (the program uses: {sorted(statuses)})", f"{statuses} vs {documented}")
usage = subprocess.run([f"./{STAGE}/character", "--help"], capture_output=True, text=True).stdout
opt_text = text.split("OPTIONS")[1].split("MENU")[0]
check(all(o in opt_text for o in ["-h", "--help", "-V", "--version", "--", "FILE"]), "every command-line option (--help -h --version -V -- FILE) is documented under OPTIONS", opt_text[:300])
check(all(w in usage for w in ["character [FILE]", "--help", "--version"]), "the usage printed by --help names FILE, --help, and --version", usage)
readme = open("README.md").read()
check(all(d in readme for d in ["ch21-persistence", "ch22-invariants", "ch26-final", "man -l docs/ose-character.1"]), "the README names the latest stages and how to read the manual page")
sys.exit(1 if fail else 0)
